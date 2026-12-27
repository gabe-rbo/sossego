import SuiteCore

enum UndeadGenerator {
    /// Quantas trocas seguidas sem melhora antes de recomeçar do zero.
    private static let patience = 40

    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: UndeadOptions, seed: UInt64) throws -> UndeadBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options, random: &random) { return board }
        }
    }

    private static func attempt(_ options: UndeadOptions, random: inout SeededGenerator) throws -> UndeadBoard? {
        let difficulty = options.difficulty, side = options.size.rawValue, size = GridSize(rows: side, columns: side)
        guard let mirrors = mirrors(size, random: &random), let sightlines = UndeadBoard.sightlines(size, mirrors) else { return nil }
        let cells = mirrors.indices.filter { mirrors[$0] == nil }
        // Toda casa de monstro precisa aparecer em algum olhar: as de um laço fechado só dependeriam dos totais.
        guard Set(sightlines.flatMap { $0.stops.map(\.cell) }).count == cells.count else { return nil }

        var monsters = mirrors.map { mirror in mirror == nil ? random.element(of: UndeadMonster.allCases)! : nil }
        func board() -> UndeadBoard {
            var clues = Array(repeating: 0, count: UndeadBoard.clueCount(size))
            for line in sightlines {
                for end in 0..<2 {
                    clues[line.clues[end]] = line.stops.count { monsters[$0.cell]!.isSeen(reflected: $0.isReflected[end]) }
                }
            }
            return UndeadBoard(size: size, mirrors: mirrors, clues: clues, totals: UndeadMonster.allCases.map { kind in monsters.count { $0 == kind } })!
        }
        func position() -> UndeadPosition {
            // As pistas vêm de uma solução: não há absurdo a achar.
            var position = UndeadPosition(board())
            _ = position.deduceAll(upTo: difficulty)
            return position
        }

        // Troca os monstros onde o raciocínio para, até ele chegar ao fim.
        var current = position(), idle = 0
        while current.openCount > 0 {
            try Task.checkCancellation()
            guard idle < patience else { return nil }
            let before = monsters
            let open = cells.filter { current.choices[$0].nonzeroBitCount > 1 }
            for cell in random.shuffled(open).prefix(2) { monsters[cell] = random.element(of: UndeadMonster.allCases) }
            let next = position()
            idle = next.openCount < current.openCount ? 0 : idle + 1
            if next.openCount <= current.openCount { current = next } else { monsters = before }
        }

        let result = board()
        // Os três tipos aparecem, e nenhum toma conta.
        guard result.totals.allSatisfy({ $0 * 6 >= cells.count }) else { return nil }
        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = UndeadDifficulty(rawValue: difficulty.rawValue - 1),
           let open = UndeadSolver.undecided(result, upTo: easier), open * 6 < cells.count { return nil }
        // Conferência final: a busca completa, que não usa as técnicas dos níveis médio e difícil.
        guard case .unique = UndeadSolver.solutions(of: result) else { return nil }
        return result
    }

    /// Entre um terço e metade das casas com espelhos, sem nenhum olhar que passe duas vezes pela mesma casa de monstro.
    static func mirrors(_ size: GridSize, random: inout SeededGenerator) -> [UndeadMirror?]? {
        let count = size.count / 3 + random.int(below: size.count / 6 + 1)
        var result = [UndeadMirror?](repeating: nil, count: size.count)
        for cell in random.shuffled(0..<size.count).prefix(count) { result[cell] = random.element(of: UndeadMirror.allCases) }
        return UndeadBoard.sightlines(size, result) == nil ? nil : result
    }
}
