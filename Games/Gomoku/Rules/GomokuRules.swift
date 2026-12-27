import SuiteCore

public enum GomokuMove: Codable, Hashable, Sendable {
    case place(GridPoint)
    /// Na abertura com troca, fica com uma das cores.
    case take(GomokuColor)
    /// Na abertura com troca, põe mais duas pedras e deixa a escolha para o outro.
    case extend
}

/// Gomoku: cinco pedras seguidas em um tabuleiro de quinze por quinze.
public enum GomokuRules: MultiplayerRules {
    public typealias State = GomokuState
    public typealias Move = GomokuMove

    public enum Opening: String, CaseIterable, Codable, Hashable, Sendable {
        case free
        /// A primeira preta vai no centro e a segunda fica longe dele.
        case pro
        /// Quem começa põe três pedras e o outro escolhe a cor.
        case swap

        public var name: String {
            switch self {
            case .free: "Livre"
            case .pro: "Preta afastada"
            case .swap: "Troca de cores"
            }
        }
    }

    public enum Starter: String, CaseIterable, Codable, Hashable, Sendable {
        case human, computer, random

        public var name: String {
            switch self {
            case .human: "Você"
            case .computer: "O computador"
            case .random: "Sortear"
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var opening: Opening
        /// Seis ou mais seguidas não valem.
        public var exactlyFive: Bool
        public var opponent: Opponent
        /// Quem começa contra o computador.
        public var starter: Starter

        public init(opening: Opening = .free, exactlyFive: Bool = false, opponent: Opponent = .computer(.casual),
                    starter: Starter = .human) {
            self.opening = opening
            self.exactlyFive = exactlyFive
            self.opponent = opponent
            self.starter = starter
        }
    }

    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> GomokuState {
        var random = SeededGenerator(seed: seed)
        let human = switch (options.opponent, options.starter) {
        case (.person, _), (_, .human): 0
        case (_, .computer): 1
        case (_, .random): random.int(below: 2)
        }
        return GomokuState(opening: options.opening, exactlyFive: options.exactlyFive, opponent: options.opponent,
                           humanSeat: Seat(human))
    }

    public static func applying(_ move: GomokuMove, to state: GomokuState) -> GomokuState? { state.applying(move) }

    public static func status(of state: GomokuState) -> GameStatus {
        switch state.ending {
        case nil: .playing
        case .line(let color): .finished(.won(by: [state.seat(of: color)]))
        case .full: .finished(.draw)
        }
    }

    public static func seatToMove(in state: GomokuState) -> Seat? { state.seatToMove }

    /// Nada é escondido.
    public static func observation(of state: GomokuState, for seat: Seat) -> GomokuState { state }
}

public struct GomokuState: Codable, Equatable, Sendable {
    public enum Phase: Codable, Hashable, Sendable {
        /// Faltam tantas pedras para a escolha de cor.
        case placing(left: Int)
        /// Hora de escolher a cor. Só a primeira escolha permite pôr mais duas pedras.
        case choosing(canExtend: Bool)
        case playing
    }

    public enum Ending: Codable, Hashable, Sendable {
        case line(GomokuColor)
        case full
    }

    public private(set) var board: GomokuBoard
    public let opening: GomokuRules.Opening
    public let exactlyFive: Bool
    public let opponent: Opponent
    /// Lugar da pessoa contra o computador, já sorteado. Entre duas pessoas é sempre o primeiro.
    public internal(set) var humanSeat: Seat
    public private(set) var phase: Phase
    /// Quem joga com as pretas. Na abertura com troca só vale depois da escolha.
    public private(set) var blackSeat = Seat(0)
    /// Na abertura com troca, quem põe pedras ou escolhe agora.
    private var openingSeat = Seat(0)
    public private(set) var lastPoint: GridPoint?
    public private(set) var ending: Ending?

    public init(board: GomokuBoard = GomokuBoard(), opening: GomokuRules.Opening = .free, exactlyFive: Bool = false,
                opponent: Opponent = .person, humanSeat: Seat = Seat(0)) {
        self.board = board
        self.opening = opening
        self.exactlyFive = exactlyFive
        self.opponent = opponent
        self.humanSeat = humanSeat
        phase = opening == .swap && board.count == 0 ? .placing(left: 3) : .playing
    }

    /// As cores se alternam sempre, também enquanto uma pessoa só põe as pedras da abertura.
    public var colorToMove: GomokuColor { board.count % 2 == 0 ? .black : .white }

    public var seatToMove: Seat? {
        if ending != nil { return nil }
        return phase == .playing ? seat(of: colorToMove) : openingSeat
    }

    public func seat(of color: GomokuColor) -> Seat {
        color == .black ? blackSeat : Seat(1 - blackSeat.index)
    }

    /// A cor de um lugar, ou `nil` enquanto ela não foi escolhida.
    public func color(of seat: Seat) -> GomokuColor? {
        phase == .playing ? (seat == blackSeat ? .black : .white) : nil
    }

    /// O lugar do computador, ou `nil` numa partida entre duas pessoas.
    public var computerSeat: Seat? { opponent.level == nil ? nil : Seat(1 - humanSeat.index) }

    /// Só as pretas têm casas proibidas, e só nas duas primeiras pedras da abertura afastada.
    public func isRestricted(_ point: GridPoint) -> Bool {
        guard opening == .pro else { return false }
        let center = GomokuBoard.center
        let distance = max(abs(point.row - center.row), abs(point.column - center.column))
        return board.count == 0 && distance > 0 || board.count == 2 && distance < 3
    }

    public func canPlace(at point: GridPoint) -> Bool {
        if case .choosing = phase { return false }
        return ending == nil && GomokuBoard.size.contains(point) && board.color(at: point) == nil && !isRestricted(point)
    }

    /// As pedras da linha que decidiu a partida.
    public var winningStones: Set<GridPoint> {
        guard case .line = ending, let lastPoint else { return [] }
        return board.line(through: lastPoint, exactly: exactlyFive)
    }

    func applying(_ move: GomokuMove) -> GomokuState? {
        guard ending == nil else { return nil }
        var next = self
        switch (move, phase) {
        case (.place(let point), .playing), (.place(let point), .placing):
            guard canPlace(at: point) else { return nil }
            let color = colorToMove
            next.board.place(color, at: point)
            next.lastPoint = point
            if case .placing(let left) = phase {
                if left > 1 {
                    next.phase = .placing(left: left - 1)
                } else {
                    next.phase = .choosing(canExtend: board.count == 2)
                    next.openingSeat = Seat(1 - openingSeat.index)
                }
            } else if !next.board.line(through: point, exactly: exactlyFive).isEmpty {
                next.ending = .line(color)
            } else if next.board.isFull {
                next.ending = .full
            }
        case (.take(let color), .choosing):
            next.phase = .playing
            next.blackSeat = color == .black ? openingSeat : Seat(1 - openingSeat.index)
        case (.extend, .choosing(canExtend: true)):
            next.phase = .placing(left: 2)
        default:
            return nil
        }
        return next
    }
}
