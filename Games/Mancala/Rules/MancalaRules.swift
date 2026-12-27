import SuiteCore

/// Mancala no jeito mais conhecido fora da África, também chamado de kalah: semear, encher o armazém e capturar.
public enum MancalaRules: MultiplayerRules {
    public typealias State = MancalaState
    /// A casa de onde saem as sementes, de 0 a 5 no sul e de 7 a 12 no norte.
    public typealias Move = Int

    public enum SideChoice: String, CaseIterable, Codable, Hashable, Sendable {
        case first, second, random

        public var name: String {
            switch self {
            case .first: "Você"
            case .second: "O computador"
            case .random: "Sortear"
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var rules: MancalaRuleSet
        public var opponent: Opponent
        /// Quem começa contra o computador.
        public var starter: SideChoice

        public init(rules: MancalaRuleSet = MancalaRuleSet(), opponent: Opponent = .computer(.casual),
                    starter: SideChoice = .first) {
            self.rules = rules
            self.opponent = opponent
            self.starter = starter
        }
    }

    public struct InvalidOptions: Error {}

    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> MancalaState {
        guard MancalaRuleSet.seedCounts.contains(options.rules.seeds) else { throw InvalidOptions() }
        var random = SeededGenerator(seed: seed)
        let side: MancalaSide = switch (options.opponent, options.starter) {
        case (.person, _), (_, .first): .south
        case (_, .second): .north
        case (_, .random): random.chance(1, in: 2) ? .south : .north
        }
        return MancalaState(position: MancalaPosition(rules: options.rules), opponent: options.opponent, humanSide: side)
    }

    public static func applying(_ move: Int, to state: MancalaState) -> MancalaState? { state.applying(move) }

    public static func status(of state: MancalaState) -> GameStatus {
        guard state.position.isOver else { return .playing }
        return .finished(state.winner.map { .won(by: [$0.seat]) } ?? .draw)
    }

    public static func seatToMove(in state: MancalaState) -> Seat? {
        state.position.isOver ? nil : state.position.sideToMove.seat
    }

    /// Nada é escondido.
    public static func observation(of state: MancalaState, for seat: Seat) -> MancalaPosition { state.position }
}

public struct MancalaState: Codable, Equatable, Sendable {
    public private(set) var position: MancalaPosition
    public let opponent: Opponent
    /// Lado da pessoa contra o computador, já sorteado. Entre duas pessoas é sempre o sul.
    public internal(set) var humanSide: MancalaSide
    public private(set) var lastMove: Int?
    /// Onde caiu a última semente.
    public private(set) var lastLanding: Int?
    /// Quem jogou por último ganhou outra jogada.
    public private(set) var playsAgain = false

    public init(position: MancalaPosition, opponent: Opponent = .person, humanSide: MancalaSide = .south) {
        self.position = position
        self.opponent = opponent
        self.humanSide = humanSide
    }

    /// O lugar do computador, ou `nil` numa partida entre duas pessoas.
    public var computerSeat: Seat? { opponent.level == nil ? nil : humanSide.opposite.seat }

    /// Quem venceu uma partida encerrada, ou `nil` no empate.
    public var winner: MancalaSide? {
        let south = position.store(of: .south), north = position.store(of: .north)
        return south == north ? nil : south > north ? .south : .north
    }

    func applying(_ house: Int) -> MancalaState? {
        guard position.isLegal(house) else { return nil }
        var next = self
        next.position = position.playing(house)
        next.lastMove = house
        next.lastLanding = position.landing(of: house)
        next.playsAgain = !next.position.isOver && next.position.sideToMove == position.sideToMove
        return next
    }
}

extension MancalaPosition: Codable {
    private enum CodingKeys: CodingKey { case pits, sideToMove, rules }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let position = MancalaPosition(
            pits: try container.decode([Int].self, forKey: .pits),
            sideToMove: try container.decode(MancalaSide.self, forKey: .sideToMove),
            rules: try container.decode(MancalaRuleSet.self, forKey: .rules))
        else {
            throw DecodingError.dataCorruptedError(forKey: .pits, in: container, debugDescription: "Posição impossível")
        }
        self = position
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(counts, forKey: .pits)
        try container.encode(sideToMove, forKey: .sideToMove)
        try container.encode(rules, forKey: .rules)
    }
}
