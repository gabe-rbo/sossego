import Foundation
import WinNet

// A conexão das salas sem as bibliotecas da Apple. Fala exatamente o que o Mac fala, então os dois entram na mesma sala.

/// TCP com TLS, em que a chave sai do código da sala. Cada mensagem vai precedida do seu tamanho.
@MainActor
final class NetworkLink: RoomLink {
    enum Failure: Error { case wrongCode, unreachable }

    /// O que chega antes de haver quem ouça fica guardado.
    var onMessage: ((Data) -> Void)? { didSet { deliver() } }
    var onClose: (() -> Void)?
    private let wire: Wire
    private var waiting: [Data] = []
    private var opening: ((Result<Void, Failure>) -> Void)?
    private var isClosed = false

    /// - Parameter limit: maior mensagem aceita do outro lado.
    init(_ socket: WNSocket, role: SecureChannel.Role, key: Data, limit: Int) {
        wire = Wire(socket, channel: SecureChannel(role, key: key), limit: limit)
    }

    /// Espera a conexão ficar segura. Com o código errado, falha.
    func open(timeout: Duration = .seconds(8)) async throws(Failure) {
        let expiry = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            if !Task.isCancelled { self?.finishOpening(.failure(.unreachable)) }
        }
        let result = await withCheckedContinuation { continuation in
            opening = { continuation.resume(returning: $0) }
            wire.start { [weak self] event in self?.hear(event) }
        }
        expiry.cancel()
        if case .failure = result {
            isClosed = true
            wire.stop()
        }
        try result.get()
    }

    private func finishOpening(_ result: Result<Void, Failure>) {
        let opening = opening
        self.opening = nil
        opening?(result)
    }

    private func hear(_ event: Wire.Event) {
        guard !isClosed else { return }
        switch event {
        case .opened: finishOpening(.success(()))
        case .message(let message):
            waiting.append(message)
            deliver()
        case .ended(let failure):
            if opening != nil { return finishOpening(.failure(failure)) }
            isClosed = true
            wire.stop()
            onClose?()
        }
    }

    private func deliver() {
        while !isClosed, let onMessage, !waiting.isEmpty {
            let message = waiting.removeFirst()
            wire.consumed()
            onMessage(message)
        }
    }

    func send(_ message: Data) {
        guard !isClosed else { return }
        wire.send(withUnsafeBytes(of: UInt32(message.count).bigEndian, Array.init) + message)
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        wire.finish()
    }
}

/// O lado que espera pela rede, em threads próprias.
private final class Wire: @unchecked Sendable {
    enum Event: Sendable {
        case opened
        case message(Data)
        case ended(NetworkLink.Failure)
    }

    private let socket: WNSocket
    private let limit: Int
    private let output = DispatchQueue(label: "Sossego.sala")
    /// Quantas mensagens podem esperar pela tela. Quem manda sem parar é freado, em vez de encher a memória.
    private let room = DispatchSemaphore(value: 64)
    private let lock = NSLock()
    // Só com `lock`.
    private var channel: SecureChannel
    private var isStopped = false
    private var hasStarted = false

    init(_ socket: WNSocket, channel: SecureChannel, limit: Int) {
        (self.socket, self.channel, self.limit) = (socket, channel, limit)
    }

    deinit { if !hasStarted { wn_close(socket) } }

    private var shouldStop: Bool { lock.withLock { isStopped } }

    func start(_ report: @escaping @MainActor @Sendable (Event) -> Void) {
        lock.withLock { hasStarted = true }
        let tell: @Sendable (Event) -> Void = { event in
            DispatchQueue.main.async { MainActor.assumeIsolated { report(event) } }
        }
        let thread = Thread { [self] in
            let failure = read(tell)
            stop()
            // Só depois de a última escrita terminar o número da conexão pode ser devolvido ao sistema.
            output.async { [self] in wn_close(socket) }
            tell(.ended(failure))
        }
        thread.name = "Sala"
        thread.start()
    }

    /// Lê até a conexão acabar e diz por quê.
    private func read(_ tell: @Sendable (Event) -> Void) -> NetworkLink.Failure {
        push { $0.start() }
        var bytes = [UInt8](repeating: 0, count: 1 << 16)
        var text: [UInt8] = []
        var isOpen = false
        while !shouldStop {
            let count = Int(wn_receive(socket, &bytes, Int32(bytes.count)))
            guard count >= 0 else { return .unreachable }
            guard count > 0 else { continue }
            var result = SecureChannel.Output()
            var failure: SecureChannel.Failure?
            // As respostas entram na fila com a chave na mão, para saírem na ordem em que foram cifradas.
            lock.withLock {
                do throws(SecureChannel.Failure) { try channel.receive(Array(bytes[..<count]), &result) } catch { failure = error }
                if !result.bytes.isEmpty { write(result.bytes) }
            }
            if !isOpen, lock.withLock({ channel.isOpen }) {
                isOpen = true
                tell(.opened)
            }
            text += result.received
            while text.count >= 4 {
                let size = text[..<4].reduce(0) { $0 << 8 | Int($1) }
                guard (1...limit).contains(size) else { return .unreachable }
                guard text.count >= 4 + size else { break }
                while room.wait(timeout: .now() + 0.25) == .timedOut { if shouldStop { return .unreachable } }
                tell(.message(Data(text[4..<(4 + size)])))
                text.removeFirst(4 + size)
            }
            if let failure { return failure == .wrongCode ? .wrongCode : .unreachable }
            if result.isClosed { return .unreachable }
        }
        return .unreachable
    }

    func consumed() { room.signal() }

    func send(_ data: [UInt8]) { push { $0.seal(data) } }

    private func push(_ make: (inout SecureChannel) -> [UInt8]) {
        lock.withLock {
            let bytes = make(&channel)
            if !isStopped, !bytes.isEmpty { write(bytes) }
        }
    }

    private func write(_ bytes: [UInt8]) {
        output.async { [self] in
            var sent = 0
            while sent < bytes.count, !shouldStop {
                let count = bytes.withUnsafeBufferPointer {
                    wn_send(socket, $0.baseAddress! + sent, Int32(min($0.count - sent, 1 << 20)))
                }
                guard count >= 0 else { return stop() }
                sent += Int(count)
            }
        }
    }

    /// Entrega o que já foi mandado, despede-se e fecha.
    func finish() {
        push { $0.goodbye() }
        output.async { [self] in if !shouldStop { wn_finish(socket) } }
        // Se o outro lado sumiu, o envio não termina.
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [self] in stop() }
    }

    func stop() { lock.withLock { isStopped = true } }
}

/// Anuncia a sala na rede e aceita quem tem o código.
@MainActor
final class RoomListener {
    enum Failure: Error { case unavailable }

    var onLink: ((NetworkLink) -> Void)?
    var onFailure: ((String) -> Void)?
    /// A sala já pode ser achada pelos outros computadores.
    var onAnnounced: (() -> Void)?
    private(set) var isAnnounced = false
    private var hasFailed = false
    private let key: Data
    private let stopping = Flag()
    let port: UInt16
    #if os(Windows)
    private var announcement: OpaquePointer?
    #endif
    /// Conexões ainda sem código conferido. O limite impede tentar códigos aos montes.
    private var opening = 0
    private var failures = 0

    init(key: Data, salt: Data) throws {
        self.key = key
        var port: UInt16 = 0
        let socket = wn_listen(&port)
        guard socket >= 0 else { throw Failure.unavailable }
        self.port = port
        let thread = Thread { [weak self, stopping] in
            while !stopping.isOn {
                let other = wn_accept(socket)
                if other == -2 { break }
                if other >= 0 {
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { if let self { self.accept(other) } else { wn_close(other) } }
                    }
                }
            }
            wn_close(socket)
        }
        thread.name = "Sala aberta"
        thread.start()
        announce(salt: salt)
    }

    private func announce(salt: Data) {
        #if os(Windows)
        let report = Report { [weak self] isAnnounced in self?.announced(isAnnounced) }
        let context = Unmanaged.passRetained(report)
        announcement = wn_announce(
            RoomProtocol.service, UUID().uuidString, port, String(RoomProtocol.version), salt.base64EncodedString(),
            { @Sendable context, isAnnounced in
                let report = Unmanaged<Report>.fromOpaque(context!).takeUnretainedValue()
                DispatchQueue.main.async { MainActor.assumeIsolated { report.tell(isAnnounced == 1) } }
            }, context.toOpaque())
        if announcement == nil {
            context.release()
            // Quem abriu a sala ainda não ligou os avisos.
            DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.announced(false) } }
        }
        #endif
    }

    private func announced(_ isDone: Bool) {
        guard !stopping.isOn else { return }
        if isDone {
            isAnnounced = true
            onAnnounced?()
        } else {
            hasFailed = true
            onFailure?(networkText)
        }
    }

    /// Espera o anúncio sair. Devolve `false` se o prazo passou; uma falha encerra a espera e chega por `onFailure`.
    func waitUntilAnnounced(for timeout: Duration = .seconds(30)) async -> Bool {
        let end = ContinuousClock.now + timeout
        while !isAnnounced, !hasFailed, !Task.isCancelled, ContinuousClock.now < end {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return isAnnounced || hasFailed
    }

    private func accept(_ socket: WNSocket) {
        guard !stopping.isOn, opening < 8, failures < 200 else { return wn_close(socket) }
        opening += 1
        let link = NetworkLink(socket, role: .host, key: key, limit: RoomProtocol.guestLimit)
        Task {
            do {
                try await link.open()
                if stopping.isOn { link.close() } else { onLink?(link) }
            } catch {
                failures += 1
                // Cada erro segura a vaga por um segundo.
                try? await Task.sleep(for: .seconds(1))
            }
            opening -= 1
        }
    }

    func stop() {
        stopping.turnOn()
        #if os(Windows)
        wn_announce_stop(announcement)
        announcement = nil
        #endif
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isOn: Bool { lock.withLock { value } }
    func turnOn() { lock.withLock { value = true } }
}

#if os(Windows)
private final class Report: Sendable {
    let tell: @MainActor @Sendable (Bool) -> Void
    init(_ tell: @escaping @MainActor @Sendable (Bool) -> Void) { self.tell = tell }
}
#endif

/// Procura na rede a sala que aceita um código.
@MainActor
enum RoomFinder {
    enum Failure: Error, Equatable {
        case notFound, otherVersion
        case network(String)
    }

    struct Place: Hashable, Sendable {
        var host: String
        var port: UInt16
        var version: String?
        var salt: String?
    }

    private enum Event: Sendable {
        case found(Place)
        case opened(NetworkLink)
        case expired
    }

    static func connect(code: RoomCode, timeout: Duration = .seconds(20)) async throws -> NetworkLink {
        let (events, feed) = AsyncStream.makeStream(of: Event.self)
        #if os(Windows)
        let context = Unmanaged.passRetained(Feed { feed.yield(.found($0)) })
        let browser = wn_browse(RoomProtocol.service, { @Sendable context, _, host, port, version, salt in
            Unmanaged<Feed>.fromOpaque(context!).takeUnretainedValue().found(Place(
                host: String(cString: host!), port: port, version: version.map { String(cString: $0) },
                salt: salt.map { String(cString: $0) }))
        }, context.toOpaque())
        defer {
            wn_browse_stop(browser)
            context.release()
        }
        guard browser != nil else { throw Failure.network(networkText) }
        #endif
        var attempts = [Task {
            try? await Task.sleep(for: timeout)
            feed.yield(.expired)
        }]
        defer {
            feed.finish()
            attempts.forEach { $0.cancel() }
        }

        var tried: Set<Place> = []
        var failure = Failure.notFound
        for await event in events {
            switch event {
            case .found(let place):
                guard tried.insert(place).inserted, let salt = place.salt.flatMap(saltData) else { continue }
                guard place.version == String(RoomProtocol.version) else {
                    failure = .otherVersion
                    continue
                }
                // Cada sala é tentada à parte, para uma que não responde não atrasar as outras.
                attempts.append(Task {
                    let key = await Task.detached { code.key(salt: salt) }.value
                    guard !Task.isCancelled, let link = try? await open(place, key: key) else { return }
                    if Task.isCancelled { link.close() } else { feed.yield(.opened(link)) }
                })
            case .opened(let link): return link
            case .expired: throw failure
            }
        }
        throw CancellationError()
    }

    /// O Windows tira os `=` do fim do que o Mac anuncia; aqui eles voltam.
    static func saltData(_ text: String) -> Data? {
        let letters = text.prefix { $0 != "=" }
        return Data(base64Encoded: letters + String(repeating: "=", count: (4 - letters.count % 4) % 4))
    }

    static func open(_ place: Place, key: Data) async throws(NetworkLink.Failure) -> NetworkLink {
        let socket = await Task.detached { wn_connect(place.host, place.port, 8000) }.value
        guard socket >= 0 else { throw .unreachable }
        let link = NetworkLink(socket, role: .guest, key: key, limit: RoomProtocol.hostLimit)
        try await link.open()
        return link
    }
}

#if os(Windows)
private final class Feed: Sendable {
    let found: @Sendable (RoomFinder.Place) -> Void
    init(_ found: @escaping @Sendable (RoomFinder.Place) -> Void) { self.found = found }
}
#endif

private let networkText = "Não foi possível usar a rede local. Confira se o Wi-Fi está ligado."
