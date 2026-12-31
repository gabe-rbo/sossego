import SuiteCore

/// Damas, com as regras de cada lugar como opções.
public enum DamasRules: MultiplayerRules {
    public typealias State = DamasState
    public typealias Move = DamasMove

    public enum ColorChoice: String, CaseIterable, Codable, Hashable, Sendable {
        case white, black, random

        public var name: String {
            switch self {
            case .white: "Brancas"
            case .black: "Pretas"
            case .random: "Sortear"
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var rules: DamasRuleSet
        public var opponent: Opponent
        /// Peças da pessoa. Só importa contra o computador.
        public var humanColor: ColorChoice

        public init(
            rules: DamasRuleSet = .brazilian, opponent: Opponent = .computer(.casual), humanColor: ColorChoice = .white
        ) {
            self.rules = rules
            self.opponent = opponent
            self.humanColor = humanColor
        }
    }

    public struct InvalidOptions: Error {}

    public static let rulesVersion = 2
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> DamasState {
        guard options.rules.isValid else { throw InvalidOptions() }
        var random = SeededGenerator(seed: seed)
        let color: DamasColor = switch (options.opponent, options.humanColor) {
        case (.person, _), (_, .white): .white
        case (_, .black): .black
        case (_, .random): random.chance(1, in: 2) ? .white : .black
        }
        return DamasState(
            position: DamasPosition(rules: options.rules), opponent: options.opponent, humanColor: color)
    }

    public static func applying(_ move: DamasMove, to state: DamasState) -> DamasState? { state.applying(move) }

    public static func status(of state: DamasState) -> GameStatus {
        switch state.ending {
        case nil: .playing
        case .noMoves(let winner): .finished(.won(by: [winner.seat]))
        case .repetition, .kingMoves, .endgame: .finished(.draw)
        }
    }

    public static func seatToMove(in state: DamasState) -> Seat? {
        state.ending == nil ? state.position.sideToMove.seat : nil
    }

    public static func observation(of state: DamasState, for seat: Seat) -> DamasObservation {
        DamasObservation(position: state.position, previousKeys: state.previousKeys)
    }
}

/// O que o computador recebe. Nas damas nada é escondido.
public struct DamasObservation: Sendable {
    public let position: DamasPosition
    /// Posições anteriores que ainda podem se repetir.
    public let previousKeys: [UInt64]
}

public struct DamasState: Codable, Equatable, Sendable {
    public enum Ending: Codable, Hashable, Sendable {
        /// Quem tinha a vez ficou sem peças ou sem saída. No perde-ganha, foi quem venceu.
        case noMoves(winner: DamasColor)
        case repetition
        case kingMoves
        case endgame

        public var winner: DamasColor? {
            if case .noMoves(let winner) = self { winner } else { nil }
        }
    }

    public private(set) var position: DamasPosition
    public let opponent: Opponent
    /// Cor da pessoa contra o computador, já sorteada. Entre duas pessoas é sempre a branca.
    public internal(set) var humanColor: DamasColor
    /// Chaves das posições desde a última jogada sem volta, sem a atual.
    private(set) var previousKeys: [UInt64] = []
    public private(set) var lastMove: DamasMove?
    /// As casas por onde a última peça passou, com a de saída.
    public private(set) var lastRoute: [Int] = []
    public private(set) var ending: Ending?

    public init(position: DamasPosition, opponent: Opponent = .person, humanColor: DamasColor = .white) {
        self.position = position
        self.opponent = opponent
        self.humanColor = humanColor
        ending = findEnding()
    }

    /// O lugar do computador, ou `nil` numa partida entre duas pessoas.
    public var computerSeat: Seat? { opponent.level == nil ? nil : humanColor.opposite.seat }

    public var legalMoves: [DamasMove] { ending == nil ? position.legalMoves : [] }

    func applying(_ move: DamasMove) -> DamasState? {
        guard legalMoves.contains(move) else { return nil }
        var next = self
        next.previousKeys.append(position.key)
        next.position = position.applying(move)
        if next.position.reversiblePlies == 0 { next.previousKeys = [] }
        next.lastMove = move
        next.lastRoute = [move.from] + (position.routes(of: move).first ?? [move.to])
        next.ending = next.findEnding()
        return next
    }

    private func findEnding() -> Ending? {
        if position.legalMoves.isEmpty {
            let loser = position.sideToMove
            return .noMoves(winner: position.rules.fewestWins ? loser : loser.opposite)
        }
        if previousKeys.count(where: { $0 == position.key }) >= 2 { return .repetition }
        if position.isEndgameDraw { return .endgame }
        if position.isKingMoveDraw { return .kingMoves }
        return nil
    }
}
