import SuiteCore

/// Modelo de jogo: apertar uma lâmpada troca o estado dela e das vizinhas. Apague todas.
public enum __NAME__Rules: GameRules {
    public struct Options: Codable, Hashable, Sendable {
        public var side: Int
        public init(side: Int = 5) { self.side = side }
    }

    public struct State: Codable, Equatable, Sendable {
        public let size: GridSize
        public internal(set) var isLit: [Bool]
    }

    public typealias Move = GridPoint

    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        let size = GridSize(rows: options.side, columns: options.side)
        let dark = State(size: size, isLit: Array(repeating: false, count: size.count))
        var random = SeededGenerator(seed: seed)
        // Partir da solução garante que sempre existe uma.
        while true {
            try Task.checkCancellation()
            let state = size.points.reduce(dark) { state, point in
                random.chance(1, in: 2) ? applying(point, to: state)! : state
            }
            if status(of: state) == .playing { return state }
        }
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        guard state.size.contains(move) else { return nil }
        var next = state
        for point in [move] + state.size.neighbors(of: move) { next.isLit[state.size.index(point)].toggle() }
        return next
    }

    public static func status(of state: State) -> GameStatus {
        state.isLit.contains(true) ? .playing : .finished(.solved)
    }
}
