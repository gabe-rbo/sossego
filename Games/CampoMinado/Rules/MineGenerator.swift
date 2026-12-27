import SuiteCore

enum MineGenerator {
    /// Sorteia campos até um se resolver sem chutar, a partir da abertura inicial, no nível pedido.
    static func field(options: MineOptions, seed: UInt64) throws -> MineState {
        let salt = UInt64(options.difficulty.rawValue) << 56 ^ UInt64(options.size.rawValue) << 48
        var seeds = SeededGenerator(seed: seed ^ salt)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let state = try attempt(options, random: &random) { return state }
        }
    }

    private static func attempt(_ options: MineOptions, random: inout SeededGenerator) throws -> MineState? {
        let field = MineField(rows: options.size.rows, columns: options.size.columns)
        // A abertura inicial fica longe das bordas e sem nenhuma mina em volta.
        let row = 2 + random.int(below: field.rows - 4), column = 2 + random.int(below: field.columns - 4)
        let start = row * field.columns + column
        let clear = Set(field.neighbors(of: start) + [start])
        let free = (0..<field.count).filter { !clear.contains($0) }
        let mines = Array(random.shuffled(free).prefix(options.mineCount))
        guard var state = MineState(field: field, mines: mines) else { return nil }
        state.open(start)

        guard !state.isCleared else { return nil }
        let level = options.difficulty
        // Este nível limpa o campo, e o anterior para deixando ao menos um sexto das casas sem mina fechadas.
        if let previous = MineDifficulty(rawValue: level.rawValue - 1),
            6 * closedSafeCells(try play(state, upTo: previous)) < field.count - options.mineCount {
            return nil
        }
        return try play(state, upTo: level).isCleared ? state : nil
    }

    static func closedSafeCells(_ state: MineState) -> Int {
        state.field.count - state.mineCount - state.opened.count { $0 }
    }

    /// Joga só pelo que se vê, sem chutar, e devolve o campo como ficou: limpo ou parado onde o nível não basta.
    static func play(_ start: MineState, upTo level: MineDifficulty) throws -> MineState {
        var state = start
        var knowledge = MineKnowledge(state.view)
        while !state.isCleared {
            try Task.checkCancellation()
            var (safe, mines) = knowledge.sweep()
            if safe.isEmpty && mines.isEmpty {
                guard let step = knowledge.nextStep(upTo: level) else { break }
                (safe, mines) = (step.safe, step.mines)
            }
            knowledge.markMines(mines)
            var didOpen = false
            for i in safe where !state.opened[i] {
                state.open(i)
                didOpen = true
            }
            if didOpen { knowledge.view = state.view }
        }
        return state
    }
}
