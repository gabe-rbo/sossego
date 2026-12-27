import SuiteCore

/// Reversi: prender peças do adversário entre duas suas para virá-las.
public enum ReversiRules: MultiplayerRules {
    public typealias State = ReversiState
    /// A casa em que se põe a peça. Passar a vez é automático, porque só acontece quando não há escolha.
    public typealias Move = GridPoint

    public enum ColorChoice: String, CaseIterable, Codable, Hashable, Sendable {
        case black, white, random

        public var name: String {
            switch self {
            case .black: "Pretas (começam)"
            case .white: "Brancas"
            case .random: "Sortear"
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var side: Int
        /// As quatro primeiras peças são postas pelos jogadores no centro, como no reversi antigo.
        public var freeStart: Bool
        /// Vence quem terminar com menos peças.
        public var fewestWins: Bool
        public var opponent: Opponent
        /// Peças da pessoa. Só importa contra o computador.
        public var humanColor: ColorChoice

        public init(
            side: Int = 8, freeStart: Bool = false, fewestWins: Bool = false,
            opponent: Opponent = .computer(.casual), humanColor: ColorChoice = .black
        ) {
            self.side = side
            self.freeStart = freeStart
            self.fewestWins = fewestWins
            self.opponent = opponent
            self.humanColor = humanColor
        }
    }

    public struct InvalidOptions: Error {}

    public static let sides = [6, 8]
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> ReversiState {
        guard sides.contains(options.side) else { throw InvalidOptions() }
        var random = SeededGenerator(seed: seed)
        let color: ReversiColor = switch (options.opponent, options.humanColor) {
        case (.person, _), (_, .black): .black
        case (_, .white): .white
        case (_, .random): random.chance(1, in: 2) ? .black : .white
        }
        return ReversiState(
            position: ReversiPosition(side: options.side, freeStart: options.freeStart, fewestWins: options.fewestWins),
            opponent: options.opponent, humanColor: color)
    }

    public static func applying(_ move: GridPoint, to state: ReversiState) -> ReversiState? { state.applying(move) }

    public static func status(of state: ReversiState) -> GameStatus {
        guard state.position.isOver else { return .playing }
        return .finished(state.position.winner.map { .won(by: [$0.seat]) } ?? .draw)
    }

    public static func seatToMove(in state: ReversiState) -> Seat? {
        state.position.isOver ? nil : state.position.colorToMove.seat
    }

    /// Nada é escondido.
    public static func observation(of state: ReversiState, for seat: Seat) -> ReversiPosition { state.position }
}

public struct ReversiState: Codable, Equatable, Sendable {
    public private(set) var position: ReversiPosition
    public let opponent: Opponent
    /// Cor da pessoa contra o computador, já sorteada. Entre duas pessoas é sempre a preta.
    public internal(set) var humanColor: ReversiColor
    public private(set) var lastMove: GridPoint?
    /// Peças viradas pela última jogada.
    public private(set) var lastFlips: [GridPoint] = []
    /// Quem acabou de perder a vez por não ter onde jogar.
    public private(set) var passed: ReversiColor?

    /// Se quem tem a vez não pode jogar e o outro pode, a vez passa já.
    public init(position: ReversiPosition, opponent: Opponent = .person, humanColor: ReversiColor = .black) {
        self.position = position
        self.opponent = opponent
        self.humanColor = humanColor
        passIfStuck()
    }

    /// O lugar do computador, ou `nil` numa partida entre duas pessoas.
    public var computerSeat: Seat? { opponent.level == nil ? nil : humanColor.opposite.seat }

    func applying(_ move: GridPoint) -> ReversiState? {
        guard position.size.contains(move) else { return nil }
        let bit = ReversiPosition.bit(move.row, move.column)
        guard position.legalBits & bit != 0 else { return nil }
        var next = self
        next.position = position.placing(bit)
        next.lastMove = move
        let mover = position.colorToMove
        next.lastFlips = position.size.points.filter {
            position.color(at: $0) == mover.opposite && next.position.color(at: $0) == mover
        }
        next.passed = nil
        next.passIfStuck()
        return next
    }

    private mutating func passIfStuck() {
        guard position.legalBits == 0, position.opponentCanMove else { return }
        passed = position.colorToMove
        position = position.passing()
    }
}

// MARK: Notação e arquivo

extension ReversiPosition: Codable {
    /// Uma linha por fileira: `.` vazia, `X` preta, `O` branca. É também o formato salvo.
    public init?(_ text: String, colorToMove: ReversiColor, freeStart: Bool = false, fewestWins: Bool = false) {
        let rows = text.split(separator: "\n").map { $0.filter { $0 != " " } }
        guard ReversiRules.sides.contains(rows.count), rows.allSatisfy({ $0.count == rows.count }) else { return nil }
        var (black, white) = (UInt64(0), UInt64(0))
        for (row, line) in rows.enumerated() {
            for (column, character) in line.enumerated() {
                switch character {
                case ".": break
                case "X": black |= Self.bit(row, column)
                case "O": white |= Self.bit(row, column)
                default: return nil
                }
            }
        }
        self.init(side: rows.count, black: black, white: white, colorToMove: colorToMove, freeStart: freeStart,
                  fewestWins: fewestWins)
    }

    public var text: String {
        (0..<side).map { row in
            (0..<side).map { column in
                switch color(at: GridPoint(row, column)) {
                case nil: "."
                case .black: "X"
                case .white: "O"
                }
            }.joined()
        }.joined(separator: "\n")
    }

    private enum CodingKeys: CodingKey { case board, colorToMove, freeStart, fewestWins }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let position = ReversiPosition(
            try container.decode(String.self, forKey: .board),
            colorToMove: try container.decode(ReversiColor.self, forKey: .colorToMove),
            freeStart: try container.decode(Bool.self, forKey: .freeStart),
            fewestWins: try container.decode(Bool.self, forKey: .fewestWins))
        else {
            throw DecodingError.dataCorruptedError(forKey: .board, in: container, debugDescription: "Posição impossível")
        }
        self = position
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .board)
        try container.encode(colorToMove, forKey: .colorToMove)
        try container.encode(freeStart, forKey: .freeStart)
        try container.encode(fewestWins, forKey: .fewestWins)
    }
}

extension GridPoint {
    /// Notação usual do reversi: a letra é a coluna e o número é a linha, como em "d3".
    public var reversiName: String { "\(Character(UnicodeScalar(UInt8(97 + column))))\(row + 1)" }
}
