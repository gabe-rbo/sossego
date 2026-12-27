import SuiteCore

/// Hex: cada cor tenta ligar as suas duas bordas. Num tabuleiro cheio exatamente uma consegue, então não
/// existe empate.
public enum HexRules: MultiplayerRules {
    public typealias State = HexState
    public typealias Move = HexMove

    public enum Starter: String, CaseIterable, Codable, Hashable, Sendable {
        case human, computer, random

        public var name: String {
            switch self {
            case .human: "Você"
            case .computer: "Computador"
            case .random: "Sortear"
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        /// Casas em cada lado. Só os valores de `sides`.
        public var side: Int
        /// Depois da primeira pedra, o segundo jogador pode ficar com ela.
        public var allowsSwap: Bool
        public var opponent: Opponent
        /// Quem faz a primeira jogada. Só importa contra o computador.
        public var starter: Starter

        public init(
            side: Int = 11, allowsSwap: Bool = true, opponent: Opponent = .computer(.casual), starter: Starter = .human
        ) {
            self.side = side
            self.allowsSwap = allowsSwap
            self.opponent = opponent
            self.starter = starter
        }
    }

    public struct InvalidOptions: Error {}

    public static let sides = [5, 7, 9, 11, 13]
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> HexState {
        guard sides.contains(options.side) else { throw InvalidOptions() }
        var random = SeededGenerator(seed: seed)
        let humanStarts = switch (options.opponent, options.starter) {
        case (.person, _), (_, .human): true
        case (_, .computer): false
        case (_, .random): random.chance(1, in: 2)
        }
        return HexState(
            side: options.side, allowsSwap: options.allowsSwap, opponent: options.opponent,
            humanColor: humanStarts ? .red : .blue)
    }

    public static func applying(_ move: HexMove, to state: HexState) -> HexState? { state.applying(move) }

    public static func status(of state: HexState) -> GameStatus {
        state.winner.map { .finished(.won(by: [$0.seat])) } ?? .playing
    }

    public static func seatToMove(in state: HexState) -> Seat? {
        state.winner == nil ? state.colorToMove.seat : nil
    }

    public static func observation(of state: HexState, for seat: Seat) -> HexObservation {
        HexObservation(board: state.board, color: state.colorToMove, canSwap: state.canSwap,
                       opponentMaySwap: state.allowsSwap && state.moveCount == 0)
    }
}

/// O que o computador recebe. No Hex nada é escondido.
public struct HexObservation: Hashable, Sendable {
    public let board: HexBoard
    /// De quem é a vez.
    public let color: HexColor
    public let canSwap: Bool
    /// A pedra colocada agora poderá ser trocada pelo adversário.
    public let opponentMaySwap: Bool

    public init(board: HexBoard, color: HexColor, canSwap: Bool = false, opponentMaySwap: Bool = false) {
        self.board = board
        self.color = color
        self.canSwap = canSwap
        self.opponentMaySwap = opponentMaySwap
    }
}
