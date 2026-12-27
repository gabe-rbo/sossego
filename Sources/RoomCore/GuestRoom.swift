import Foundation
import Observation

/// A sala no Mac de quem entrou com o código.
///
/// Se a conexão cai, tenta voltar sozinha por um tempo, com o mesmo lugar.
@MainActor @Observable
public final class GuestRoom {
    public enum Phase: Equatable, Sendable {
        case connecting
        case joined
        case reconnecting
        /// Acabou, com o motivo.
        case over(String)
    }

    public private(set) var phase = Phase.connecting
    public private(set) var info: RoomInfo?
    /// A partida inteira até agora, vista deste lugar.
    public private(set) var table: TableUpdate?
    /// Chegou a parte `update` da mesa; `table` já a inclui.
    @ObservationIgnored public var onTable: ((_ update: TableUpdate) -> Void)?

    /// Acabou por qualquer motivo que não seja `leave`.
    @ObservationIgnored public var onOver: ((_ reason: String) -> Void)?

    typealias Connector = @MainActor () async throws -> any RoomLink

    private let name: String
    @ObservationIgnored private let token = UUID()
    @ObservationIgnored private let connector: Connector
    /// Quanto tempo insistir depois de uma queda.
    @ObservationIgnored private let patience: Duration
    /// Até quando insistir. Vale até a sala confirmar o lugar, e não só até a conexão abrir.
    @ObservationIgnored private var deadline: ContinuousClock.Instant?
    @ObservationIgnored private var link: (any RoomLink)?
    @ObservationIgnored private var lastHeard = ContinuousClock.now
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var heartbeat: Task<Void, Never>?
    @ObservationIgnored private var activity: (any NSObjectProtocol)?

    public convenience init(code: RoomCode, name: String) {
        self.init(name: name, patience: .seconds(90)) { try await RoomFinder.connect(code: code) }
    }

    init(name: String, patience: Duration, connector: @escaping Connector) {
        self.name = name
        self.patience = patience
        self.connector = connector
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Em uma sala com outros jogadores")
        work = Task { [weak self] in await self?.connect() }
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: RoomHeartbeat.interval)
                self?.beat()
            }
        }
    }

    public var isOver: Bool { if case .over = phase { true } else { false } }

    // MARK: Conexão

    private func connect() async {
        do {
            attach(try await connector())
        } catch {
            guard !Task.isCancelled, !isOver else { return }
            finish(Self.text(for: error))
        }
    }

    private static func text(for error: any Error) -> String {
        switch error as? RoomFinder.Failure {
        case .otherVersion: RoomRefusal.otherVersion.text
        case .network(let text): text
        default: "Nenhuma sala com esse código neste Wi-Fi. Confira o código e se os dois Macs estão na mesma rede."
        }
    }

    private func reconnect() {
        guard !isOver else { return }
        phase = .reconnecting
        let end = deadline ?? .now + patience
        deadline = end
        work = Task { [weak self] in
            while !Task.isCancelled, ContinuousClock.now < end {
                guard let connector = self?.connector else { return }
                if let link = try? await connector() {
                    guard let self, !Task.isCancelled, !self.isOver else { return link.close() }
                    return self.attach(link)
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
            if !Task.isCancelled { self?.finish("A conexão com a sala se perdeu.") }
        }
    }

    private func attach(_ link: any RoomLink) {
        guard !isOver else { return link.close() }
        self.link = link
        lastHeard = .now
        link.onClose = { [weak self] in
            self?.link = nil
            self?.reconnect()
        }
        link.onMessage = { [weak self] in self?.receive($0) }
        transmit(.hello(version: RoomProtocol.version, token: token, name: name))
    }

    private func receive(_ data: Data) {
        guard !isOver else { return }
        lastHeard = .now
        guard let message = try? JSONDecoder().decode(HostMessage.self, from: data) else {
            return finish(RoomRefusal.otherVersion.text)
        }
        switch message {
        case .welcome:
            phase = .joined
            deadline = nil
        case .refused(let refusal): finish(refusal.text)
        case .info(let info): self.info = info
        case .table(let update): merge(update)
        case .closed: finish("Quem abriu a sala a encerrou.")
        case .ping: break
        }
    }

    private func merge(_ update: TableUpdate) {
        if update.options != nil {
            table = update
        } else {
            guard var whole = table, whole.match == update.match, whole.cursor + update.steps.count == update.cursor
            else { return }
            let steps = whole.steps + update.steps
            let options = whole.options
            whole = update
            whole.steps = steps
            whole.options = options
            table = whole
        }
        onTable?(update)
    }

    // MARK: Ações

    public func play(_ move: Data) {
        guard let table else { return }
        transmit(.move(match: table.match, cursor: table.cursor, move: move))
    }

    public func leave() {
        guard !isOver else { return }
        transmit(.leave)
        onOver = nil
        finish("")
    }

    private func transmit(_ message: GuestMessage) {
        guard let link, let data = try? JSONEncoder().encode(message) else { return }
        link.send(data)
    }

    private func beat() {
        guard let link else { return }
        if lastHeard.duration(to: .now) > RoomHeartbeat.limit {
            link.close()
            self.link = nil
            reconnect()
        } else {
            transmit(.ping)
        }
    }

    private func finish(_ text: String) {
        guard !isOver else { return }
        phase = .over(text)
        work?.cancel()
        heartbeat?.cancel()
        link?.close()
        link = nil
        onTable = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        let onOver = onOver
        self.onOver = nil
        onOver?(text)
    }
}
