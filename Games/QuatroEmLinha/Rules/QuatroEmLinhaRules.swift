import SuiteCore

/// Quatro em linha: soltar peças nas colunas até formar uma linha de quatro.
public enum QuatroEmLinhaRules: MultiplayerRules {
    public typealias State = FourState
    public typealias Move = FourMove

    public enum ColorChoice: String, CaseIterable, Codable, Hashable, Sendable {
        case green, orange, random

        public var name: String {
            switch self {
            case .green: "Verdes (começam)"
            case .orange: "Laranjas"
            case .random: "Sortear"
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var board: FourBoardSize
        /// Quantas peças seguidas formam a linha.
        public var goal: Int
        /// No lugar de soltar uma peça, vale tirar uma sua da fileira de baixo.
        public var allowsPop: Bool
        /// Quem forma a linha perde.
        public var lineLoses: Bool
        public var opponent: Opponent
        /// Peças da pessoa. Só importa contra o computador.
        public var humanColor: ColorChoice

        public init(
            board: FourBoardSize = .classic, goal: Int = 4, allowsPop: Bool = false, lineLoses: Bool = false,
            opponent: Opponent = .computer(.casual), humanColor: ColorChoice = .green
        ) {
            self.board = board
            self.goal = goal
            self.allowsPop = allowsPop
            self.lineLoses = lineLoses
            self.opponent = opponent
            self.humanColor = humanColor
        }
    }

    public struct InvalidOptions: Error {}

    public static let goals = [4, 5]
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> FourState {
        guard goals.contains(options.goal) else { throw InvalidOptions() }
        var random = SeededGenerator(seed: seed)
        let color: FourColor = switch (options.opponent, options.humanColor) {
        case (.person, _), (_, .green): .green
        case (_, .orange): .orange
        case (_, .random): random.chance(1, in: 2) ? .green : .orange
        }
        return FourState(
            position: FourPosition(
                board: options.board, goal: options.goal, allowsPop: options.allowsPop, lineLoses: options.lineLoses),
            opponent: options.opponent, humanColor: color)
    }

    public static func applying(_ move: FourMove, to state: FourState) -> FourState? { state.applying(move) }

    public static func status(of state: FourState) -> GameStatus {
        switch state.ending {
        case nil: .playing
        case .line(let winner): .finished(.won(by: [winner.seat]))
        case .full, .repetition: .finished(.draw)
        }
    }

    public static func seatToMove(in state: FourState) -> Seat? {
        state.ending == nil ? state.position.colorToMove.seat : nil
    }

    /// Nada é escondido.
    public static func observation(of state: FourState, for seat: Seat) -> FourObservation {
        FourObservation(position: state.position, previousKeys: state.previousKeys)
    }
}

public struct FourObservation: Sendable {
    public let position: FourPosition
    /// Posições anteriores, que só voltam a aparecer quando vale tirar peças.
    public let previousKeys: [UInt64]
}

public struct FourState: Codable, Equatable, Sendable {
    public enum Ending: Codable, Hashable, Sendable {
        case line(winner: FourColor)
        /// Ninguém pode jogar.
        case full
        /// A mesma posição apareceu três vezes.
        case repetition
    }

    public private(set) var position: FourPosition
    public let opponent: Opponent
    /// Cor da pessoa contra o computador, já sorteada. Entre duas pessoas é sempre a verde.
    public internal(set) var humanColor: FourColor
    private(set) var previousKeys: [UInt64] = []
    public private(set) var lastMove: FourMove?
    public private(set) var ending: Ending?

    public init(position: FourPosition, opponent: Opponent = .person, humanColor: FourColor = .green) {
        self.position = position
        self.opponent = opponent
        self.humanColor = humanColor
        ending = findEnding()
    }

    /// O lugar do computador, ou `nil` numa partida entre duas pessoas.
    public var computerSeat: Seat? { opponent.level == nil ? nil : humanColor.opposite.seat }

    /// A casa da última peça solta.
    public var lastPoint: GridPoint? {
        guard case .drop(let column) = lastMove else { return nil }
        return GridPoint(position.rows - position.height(of: column), column)
    }

    func applying(_ move: FourMove) -> FourState? {
        guard ending == nil, position.isLegal(move) else { return nil }
        var next = self
        if position.allowsPop { next.previousKeys.append(position.key) }
        next.position = position.playing(move)
        next.lastMove = move
        next.ending = next.findEnding()
        return next
    }

    private func findEnding() -> Ending? {
        if let winner = position.winner { return .line(winner: winner) }
        if previousKeys.count(where: { $0 == position.key }) >= 2 { return .repetition }
        return position.legalMoves.isEmpty ? .full : nil
    }
}

// MARK: Notação e arquivo

extension FourPosition: Codable {
    /// Uma linha por fileira, de cima para baixo: `.` vazia, `X` verde, `O` laranja. É também o formato salvo.
    /// `nil` se o tamanho não existe ou se há uma peça no ar.
    public init?(_ text: String, colorToMove: FourColor, goal: Int = 4, allowsPop: Bool = false,
                 lineLoses: Bool = false, plies: Int? = nil) {
        let lines = text.split(separator: "\n").map { $0.filter { $0 != " " } }
        guard let board = FourBoardSize.allCases.first(where: { size in
                  size.rows == lines.count && lines.allSatisfy { $0.count == size.columns }
              }), QuatroEmLinhaRules.goals.contains(goal), (plies ?? 0) >= 0
        else { return nil }
        var position = FourPosition(board: board, goal: goal, allowsPop: allowsPop, lineLoses: lineLoses)
        for line in lines.reversed() {
            for (column, character) in line.enumerated() where character != "." {
                guard character == "X" || character == "O" else { return nil }
                position = position.with(colorToMove: character == "X" ? .green : .orange).playing(.drop(column))
            }
        }
        guard position.text == lines.joined(separator: "\n") else { return nil }
        self = position.with(colorToMove: colorToMove, plies: plies)
    }

    public var text: String {
        (0..<rows).map { row in
            (0..<columns).map { column in
                switch color(at: GridPoint(row, column)) {
                case nil: "."
                case .green: "X"
                case .orange: "O"
                }
            }.joined()
        }.joined(separator: "\n")
    }

    private enum CodingKeys: CodingKey { case board, colorToMove, goal, allowsPop, lineLoses, plies }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let position = FourPosition(
            try container.decode(String.self, forKey: .board),
            colorToMove: try container.decode(FourColor.self, forKey: .colorToMove),
            goal: try container.decode(Int.self, forKey: .goal),
            allowsPop: try container.decode(Bool.self, forKey: .allowsPop),
            lineLoses: try container.decode(Bool.self, forKey: .lineLoses),
            plies: try container.decode(Int.self, forKey: .plies))
        else {
            throw DecodingError.dataCorruptedError(forKey: .board, in: container, debugDescription: "Posição impossível")
        }
        self = position
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .board)
        try container.encode(colorToMove, forKey: .colorToMove)
        try container.encode(goal, forKey: .goal)
        try container.encode(allowsPop, forKey: .allowsPop)
        try container.encode(lineLoses, forKey: .lineLoses)
        try container.encode(plies, forKey: .plies)
    }
}
