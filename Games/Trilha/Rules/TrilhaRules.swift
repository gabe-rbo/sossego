import SuiteCore

/// Trilha: alinhar três peças para tirar as do adversário.
public enum TrilhaRules: MultiplayerRules {
    public typealias State = TrilhaState
    public typealias Move = TrilhaMove

    public enum ColorChoice: String, CaseIterable, Codable, Hashable, Sendable {
        case white, black, random

        public var name: String {
            switch self {
            case .white: "Brancas (começam)"
            case .black: "Pretas"
            case .random: "Sortear"
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var rules: TrilhaRuleSet
        public var opponent: Opponent
        /// Peças da pessoa. Só importa contra o computador.
        public var humanColor: ColorChoice

        public init(rules: TrilhaRuleSet = TrilhaRuleSet(), opponent: Opponent = .computer(.casual),
                    humanColor: ColorChoice = .white) {
            self.rules = rules
            self.opponent = opponent
            self.humanColor = humanColor
        }
    }

    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> TrilhaState {
        var random = SeededGenerator(seed: seed)
        let color: TrilhaColor = switch (options.opponent, options.humanColor) {
        case (.person, _), (_, .white): .white
        case (_, .black): .black
        case (_, .random): random.chance(1, in: 2) ? .white : .black
        }
        return TrilhaState(position: TrilhaPosition(rules: options.rules), opponent: options.opponent, humanColor: color)
    }

    public static func applying(_ move: TrilhaMove, to state: TrilhaState) -> TrilhaState? { state.applying(move) }

    public static func status(of state: TrilhaState) -> GameStatus {
        switch state.ending {
        case nil: .playing
        case .won(let color, _): .finished(.won(by: [color.seat]))
        case .repetition, .quiet, .full: .finished(.draw)
        }
    }

    public static func seatToMove(in state: TrilhaState) -> Seat? {
        state.ending == nil ? state.position.colorToMove.seat : nil
    }

    /// Nada é escondido.
    public static func observation(of state: TrilhaState, for seat: Seat) -> TrilhaObservation {
        TrilhaObservation(position: state.position, previousKeys: state.previousKeys)
    }
}

public struct TrilhaObservation: Sendable {
    public let position: TrilhaPosition
    /// Posições anteriores que ainda podem se repetir.
    public let previousKeys: [UInt64]
}

public struct TrilhaState: Codable, Equatable, Sendable {
    public enum Ending: Codable, Hashable, Sendable {
        case won(by: TrilhaColor, TrilhaPosition.Loss)
        /// A mesma posição apareceu três vezes.
        case repetition
        /// Muitos lances sem pôr nem tirar peça.
        case quiet
        /// Nas doze peças, o tabuleiro encheu sem nenhuma captura.
        case full
    }

    public private(set) var position: TrilhaPosition
    public let opponent: Opponent
    /// Cor da pessoa contra o computador, já sorteada. Entre duas pessoas é sempre a branca.
    public internal(set) var humanColor: TrilhaColor
    /// Chaves das posições desde a última jogada sem volta, sem a atual.
    private(set) var previousKeys: [UInt64] = []
    public private(set) var lastMove: TrilhaMove?
    public private(set) var ending: Ending?

    public init(position: TrilhaPosition, opponent: Opponent = .person, humanColor: TrilhaColor = .white) {
        self.position = position
        self.opponent = opponent
        self.humanColor = humanColor
        ending = findEnding()
    }

    /// O lugar do computador, ou `nil` numa partida entre duas pessoas.
    public var computerSeat: Seat? { opponent.level == nil ? nil : humanColor.opposite.seat }

    public var legalMoves: [TrilhaMove] { ending == nil ? position.legalMoves : [] }

    func applying(_ move: TrilhaMove) -> TrilhaState? {
        guard legalMoves.contains(move) else { return nil }
        var next = self
        next.previousKeys.append(position.key)
        next.position = position.playing(move)
        if next.position.quietPlies == 0 { next.previousKeys = [] }
        next.lastMove = move
        next.ending = next.findEnding()
        return next
    }

    private func findEnding() -> Ending? {
        if let loss = position.loss { return .won(by: position.colorToMove.opposite, loss) }
        if position.isFull { return .full }
        if previousKeys.count(where: { $0 == position.key }) >= 2 { return .repetition }
        return position.isDrawnByCount ? .quiet : nil
    }
}

// MARK: Notação e arquivo

extension TrilhaMove {
    /// Como em "d2", "a1-a4" ou "d2xg7".
    public var name: String {
        let taken = captures.sorted { $0.index < $1.index }.map { "x" + $0.name }.joined()
        return (from.map { $0.name + "-" } ?? "") + to.name + taken
    }
}

extension TrilhaPosition: Codable {
    /// `points` tem um caractere por ponto, na ordem dos índices: `.` vazio, `W` branca, `B` preta. `nil` se a posição é
    /// impossível.
    public init?(_ points: String, whiteHand: Int, blackHand: Int, colorToMove: TrilhaColor,
                 rules: TrilhaRuleSet = TrilhaRuleSet(), quietPlies: Int = 0) {
        let points = points.filter { $0 != " " }
        guard points.count == 24, quietPlies >= 0 else { return nil }
        var (white, black) = (UInt32(0), UInt32(0))
        for (index, character) in points.enumerated() {
            switch character {
            case ".": break
            case "W": white |= 1 << UInt32(index)
            case "B": black |= 1 << UInt32(index)
            default: return nil
            }
        }
        for (hand, stones) in [(whiteHand, white), (blackHand, black)] {
            guard hand >= 0, hand + stones.nonzeroBitCount <= rules.pieces else { return nil }
        }
        self.init(rules: rules, white: white, black: black, whiteHand: whiteHand, blackHand: blackHand,
                  colorToMove: colorToMove, quietPlies: quietPlies)
    }

    public var text: String {
        String(TrilhaPoint.all.map { point -> Character in
            switch color(at: point) {
            case nil: "."
            case .white: "W"
            case .black: "B"
            }
        })
    }

    private enum CodingKeys: CodingKey { case points, whiteHand, blackHand, colorToMove, rules, quietPlies }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let position = TrilhaPosition(
            try container.decode(String.self, forKey: .points),
            whiteHand: try container.decode(Int.self, forKey: .whiteHand),
            blackHand: try container.decode(Int.self, forKey: .blackHand),
            colorToMove: try container.decode(TrilhaColor.self, forKey: .colorToMove),
            rules: try container.decode(TrilhaRuleSet.self, forKey: .rules),
            quietPlies: try container.decode(Int.self, forKey: .quietPlies))
        else {
            throw DecodingError.dataCorruptedError(forKey: .points, in: container, debugDescription: "Posição impossível")
        }
        self = position
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .points)
        try container.encode(hand(of: .white), forKey: .whiteHand)
        try container.encode(hand(of: .black), forKey: .blackHand)
        try container.encode(colorToMove, forKey: .colorToMove)
        try container.encode(rules, forKey: .rules)
        try container.encode(quietPlies, forKey: .quietPlies)
    }
}
