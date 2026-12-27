import Foundation
import Network
import Security

/// TCP com TLS, em que a chave sai do código da sala. Cada mensagem vai precedida do seu tamanho.
@MainActor
final class NetworkLink: RoomLink {
    enum Failure: Error { case wrongCode, unreachable }

    /// Só começa a ler quando há quem ouça, para nada se perder.
    var onMessage: ((Data) -> Void)? {
        didSet { if onMessage != nil, isReady, !isReading { isReading = true; receive() } }
    }
    var onClose: (() -> Void)?
    private var isReady = false
    private var isReading = false
    private let connection: NWConnection
    private let limit: Int
    private var opening: ((Result<Void, Failure>) -> Void)?
    private var isClosed = false

    /// - Parameter limit: maior mensagem aceita do outro lado.
    init(_ connection: NWConnection, limit: Int) {
        self.connection = connection
        self.limit = limit
    }

    /// Espera a conexão ficar segura. Com o código errado, falha.
    func open(timeout: Duration = .seconds(8)) async throws(Failure) {
        let expiry = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            if !Task.isCancelled { self?.finishOpening(.failure(.unreachable)) }
        }
        let result = await withCheckedContinuation { continuation in
            opening = { continuation.resume(returning: $0) }
            connection.stateUpdateHandler = { [weak self] state in
                MainActor.assumeIsolated { self?.change(to: state) }
            }
            connection.start(queue: .main)
        }
        expiry.cancel()
        if case .failure = result { cancel() }
        try result.get()
        isReady = true
    }

    private func finishOpening(_ result: Result<Void, Failure>) {
        let opening = opening
        self.opening = nil
        opening?(result)
    }

    private func change(to state: NWConnection.State) {
        switch state {
        case .ready: finishOpening(.success(()))
        case .waiting(let error), .failed(let error):
            if opening != nil {
                // Uma chave diferente aparece como erro de TLS, às vezes com a conexão "esperando".
                if case .tls = error { finishOpening(.failure(.wrongCode)) }
                else if case .failed = state { finishOpening(.failure(.unreachable)) }
            } else {
                drop()
            }
        case .cancelled: finishOpening(.failure(.unreachable))
        default: break
        }
    }

    func send(_ message: Data) {
        guard !isClosed else { return }
        var data = withUnsafeBytes(of: UInt32(message.count).bigEndian) { Data($0) }
        data.append(message)
        connection.send(content: data, completion: .contentProcessed { _ in })
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] header, _, _, _ in
            MainActor.assumeIsolated {
                guard let self, !self.isClosed else { return }
                guard let header, header.count == 4 else { return self.drop() }
                let count = header.reduce(0) { $0 << 8 | Int($1) }
                guard (1...self.limit).contains(count) else { return self.drop() }
                self.connection.receive(minimumIncompleteLength: count, maximumLength: count) { [weak self] body, _, _, _ in
                    MainActor.assumeIsolated {
                        guard let self, !self.isClosed else { return }
                        guard let body, body.count == count else { return self.drop() }
                        self.onMessage?(body)
                        self.receive()
                    }
                }
            }
        }
    }

    private func drop() {
        guard !isClosed else { return }
        cancel()
        onClose?()
    }

    private func cancel() {
        isClosed = true
        connection.stateUpdateHandler = nil
        connection.cancel()
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        connection.stateUpdateHandler = nil
        let connection = connection
        connection.send(content: nil, contentContext: .finalMessage, isComplete: true,
                        completion: .contentProcessed { _ in connection.cancel() })
        // Se o outro lado sumiu, o envio não termina.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { connection.cancel() }
    }

    static func parameters(key: Data) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let secure = tls.securityProtocolOptions
        let identity = Data("sossego".utf8)
        key.withUnsafeBytes { key in
            identity.withUnsafeBytes { identity in
                sec_protocol_options_add_pre_shared_key(
                    secure, DispatchData(bytes: key) as __DispatchData, DispatchData(bytes: identity) as __DispatchData)
            }
        }
        sec_protocol_options_append_tls_ciphersuite(
            secure, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        // Com chave combinada, a rede da Apple só fecha conexão em TLS 1.2.
        sec_protocol_options_set_min_tls_protocol_version(secure, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(secure, .TLSv12)
        // Toda conexão prova de novo que tem o código, em vez de retomar uma sessão anterior.
        sec_protocol_options_set_tls_resumption_enabled(secure, false)
        sec_protocol_options_set_tls_tickets_enabled(secure, false)

        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10
        tcp.connectionTimeout = 8
        let parameters = NWParameters(tls: tls, tcp: tcp)
        // Só a rede em que o Mac está, sem sair para a internet.
        parameters.acceptLocalOnly = true
        parameters.includePeerToPeer = false
        return parameters
    }
}

/// Anuncia a sala na rede e aceita quem tem o código.
@MainActor
final class RoomListener {
    var onLink: ((NetworkLink) -> Void)?
    var onFailure: ((String) -> Void)?
    /// A sala já pode ser achada pelos outros Macs.
    var onAnnounced: (() -> Void)?
    private(set) var isAnnounced = false
    private var hasFailed = false
    private let listener: NWListener
    /// Conexões ainda sem código conferido. O limite impede tentar códigos aos montes.
    private var opening = 0
    private var failures = 0

    init(key: Data, salt: Data) throws {
        listener = try NWListener(using: NetworkLink.parameters(key: key))
        listener.service = NWListener.Service(
            name: UUID().uuidString, type: RoomProtocol.service,
            txtRecord: NWTXTRecord(["v": String(RoomProtocol.version), "s": salt.base64EncodedString()]))
        listener.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .failed(let error), .waiting(let error):
                    self?.hasFailed = true
                    self?.onFailure?(roomFailureText(error))
                default: break
                }
            }
        }
        listener.serviceRegistrationUpdateHandler = { [weak self] change in
            MainActor.assumeIsolated {
                guard let self, case .add = change, !self.isAnnounced else { return }
                self.isAnnounced = true
                self.onAnnounced?()
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.accept(connection) }
        }
        listener.start(queue: .main)
    }

    /// Espera o anúncio sair. Com o Mac sobrecarregado, isso já levou mais de vinte segundos.
    /// Devolve `false` se o prazo passou; uma falha encerra a espera e chega por `onFailure`.
    func waitUntilAnnounced(for timeout: Duration = .seconds(30)) async -> Bool {
        let end = ContinuousClock.now + timeout
        while !isAnnounced, !hasFailed, !Task.isCancelled, ContinuousClock.now < end {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return isAnnounced || hasFailed
    }

    private func accept(_ connection: NWConnection) {
        guard opening < 8, failures < 200 else { return connection.cancel() }
        opening += 1
        let link = NetworkLink(connection, limit: RoomProtocol.guestLimit)
        Task {
            do {
                try await link.open()
                onLink?(link)
            } catch {
                failures += 1
                // Cada erro segura a vaga por um segundo.
                try? await Task.sleep(for: .seconds(1))
            }
            opening -= 1
        }
    }

    func stop() {
        listener.stateUpdateHandler = nil
        listener.serviceRegistrationUpdateHandler = nil
        listener.newConnectionHandler = nil
        listener.cancel()
    }
}

/// Procura na rede a sala que aceita um código.
@MainActor
enum RoomFinder {
    enum Failure: Error, Equatable {
        case notFound, otherVersion
        case network(String)
    }

    static func connect(code: RoomCode, timeout: Duration = .seconds(20)) async throws -> NetworkLink {
        let parameters = NWParameters()
        parameters.includePeerToPeer = false
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: RoomProtocol.service, domain: nil), using: parameters)
        defer { browser.cancel() }
        let (events, feed) = AsyncStream.makeStream(of: Event.self)
        browser.stateUpdateHandler = { state in
            switch state {
            case .failed(let error), .waiting(let error): feed.yield(.failed(roomFailureText(error)))
            default: break
            }
        }
        browser.browseResultsChangedHandler = { results, _ in feed.yield(.found(results)) }
        browser.start(queue: .main)
        var attempts = [Task {
            try? await Task.sleep(for: timeout)
            feed.yield(.expired)
        }]
        defer {
            feed.finish()
            attempts.forEach { $0.cancel() }
        }

        var tried: Set<NWEndpoint> = []
        var failure = Failure.notFound
        for await event in events {
            switch event {
            case .found(let results):
                for result in results where tried.insert(result.endpoint).inserted {
                    guard case .bonjour(let record) = result.metadata,
                          let salt = record["s"].flatMap({ Data(base64Encoded: $0) }) else { continue }
                    guard record["v"] == String(RoomProtocol.version) else {
                        failure = .otherVersion
                        continue
                    }
                    // Cada sala é tentada à parte, para uma que não responde não atrasar as outras.
                    let endpoint = result.endpoint
                    attempts.append(Task {
                        guard let link = await attempt(endpoint, code: code, salt: salt) else { return }
                        if Task.isCancelled { link.close() } else { feed.yield(.opened(link)) }
                    })
                }
            case .opened(let link): return link
            case .failed(let text): failure = .network(text)
            case .expired: throw failure
            }
        }
        throw CancellationError()
    }

    private static func attempt(_ endpoint: NWEndpoint, code: RoomCode, salt: Data) async -> NetworkLink? {
        let key = await Task.detached { code.key(salt: salt) }.value
        guard !Task.isCancelled else { return nil }
        let link = NetworkLink(
            NWConnection(to: endpoint, using: NetworkLink.parameters(key: key)), limit: RoomProtocol.hostLimit)
        do { try await link.open() } catch { return nil }
        return link
    }

    private enum Event: Sendable {
        case found(Set<NWBrowser.Result>)
        case opened(NetworkLink)
        case failed(String)
        case expired
    }
}

nonisolated func roomFailureText(_ error: NWError) -> String {
    if case .dns(let code) = error, code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) {
        return "O Mac não deixou o Sossego usar a rede local. Permita em Ajustes do Sistema, Privacidade e Segurança, Rede Local."
    }
    return "Não foi possível usar a rede local. Confira se o Wi-Fi está ligado."
}
