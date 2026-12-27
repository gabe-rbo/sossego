import AppKit
import Observation
import RoomCore

/// A sala em que este Mac está. Há uma por vez, como há uma janela.
@MainActor @Observable
public final class RoomCenter {
    public static let shared = RoomCenter()

    public private(set) var host: HostRoom?
    public private(set) var guest: GuestRoom?
    /// O que dizer depois que a sala acabou sem ninguém pedir.
    public var notice: String?
    /// Nomes por lugar, a partir de quem está neste Mac.
    var names: [String?] = []
    /// De quem a mesa espera uma jogada, fora quem está neste Mac.
    public internal(set) var waitingFor: [String] = []
    /// A partida da sala terminou aqui e a tela volta ao jogo local.
    @ObservationIgnored var onEnd: (() -> Void)?
    /// O jogo da sala que ainda está abrindo. Abrir pode demorar, e nesse tempo a pessoa pode desistir.
    private(set) var opening: String?
    /// Muda a cada sala aberta, entrada ou saída: uma abertura que terminou tarde demais se reconhece por ele.
    @ObservationIgnored private var attempt = 0

    init() {
        // Ao fechar o app, os outros Macs sabem na hora que a sala acabou, sem esperar a conexão cair.
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isActive else { return }
                self.leave()
                RunLoop.main.run(until: .now + 0.3)
            }
        }
    }

    public var isActive: Bool { host != nil || guest != nil }

    public func host(name: String, game: String, rulesVersion: Int, seatCount: Int) async throws -> HostRoom {
        leave()
        let mine = attempt
        opening = game
        defer { if attempt == mine { opening = nil } }
        let room = try await HostRoom.open(name: name, game: game, rulesVersion: rulesVersion, seatCount: seatCount)
        guard attempt == mine else {
            room.close()
            throw CancellationError()
        }
        host = room
        return room
    }

    /// A tela deste jogo fechou: a sala dele, aberta ou abrindo, acaba junto.
    func leave(game: String) {
        if opening == game || host?.info.game == game { leave() }
    }

    public func join(code: RoomCode, name: String) { join(GuestRoom(code: code, name: name)) }

    func join(_ room: GuestRoom) {
        leave()
        guest = room
        room.onOver = { [weak self] in self?.finish(notice: $0) }
    }

    func setHost(_ room: HostRoom) { host = room }

    /// Sai da sala; se foi este Mac que a abriu, ela acaba para todos.
    public func leave(notice: String? = nil) {
        attempt += 1
        opening = nil
        guard isActive else { return }
        let (host, guest) = (host, guest)
        finish(notice: notice)
        host?.close()
        guest?.leave()
    }

    private func finish(notice: String?) {
        host = nil
        guest = nil
        names = []
        waitingFor = []
        self.notice = notice
        let onEnd = onEnd
        self.onEnd = nil
        onEnd?()
    }

    // MARK: Nome deste jogador

    private static let nameKey = "NomeNaSala"

    public var playerName: String {
        get { UserDefaults.standard.string(forKey: Self.nameKey) ?? NSFullUserName().split(separator: " ").first.map(String.init) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: Self.nameKey) }
    }
}

/// Como chamar quem está à mesa, para os textos dos jogos.
@MainActor
public enum RoomNames {
    /// O nome da pessoa que está `seat` lugares depois de quem olha. `nil` se não há sala ou se o lugar é do
    /// computador: aí vale o texto de sempre.
    public static func name(_ seat: Int) -> String? {
        let names = RoomCenter.shared.names
        return names.indices.contains(seat) ? names[seat] : nil
    }

    /// Os nomes de todos os lugares: os das pessoas da sala no lugar dos de sempre. Quem olha continua "Você".
    public static func atTable(_ usual: [String]) -> [String] {
        usual.enumerated().map { seat, text in seat == 0 ? text : name(seat) ?? text }
    }

    /// De quem é a vez, com o nome da pessoa se o lugar for de alguém da sala.
    public static func turn(of seat: Int, _ usual: String) -> String {
        seat == 0 ? usual : name(seat).map { "Vez de \($0)" } ?? usual
    }

    /// O adversário, em jogos de dois lugares.
    public static var opponent: String? { name(1) }

    /// Como dizer que a vez é do adversário.
    public static var opponentTurn: String { opponent.map { "Vez de \($0)" } ?? "O computador está pensando" }
}
