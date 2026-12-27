import LatinKit
import SuiteCore

enum UnequalGenerator {
    /// Tenta até conseguir um enunciado que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: UnequalOptions, seed: UInt64) throws -> UnequalBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: UnequalOptions, random: inout SeededGenerator) throws -> UnequalBoard? {
        let side = options.size.rawValue, difficulty = options.difficulty
        let solution = randomLatinSquare(side: side, &random)
        var givens = Array(repeating: 0, count: side * side)
        var signs = (0..<UnequalBoard.signCount(side: side)).map { index -> UnequalSign? in
            let (first, second) = UnequalBoard.cells(ofSign: index, side: side)
            return solution[first] < solution[second] ? .less : .greater
        }
        func undecided(_ difficulty: LatinDifficulty) -> [Int] {
            LatinSolver.undecided(UnequalBoard(side: side, givens: givens, signs: signs)!.puzzle.0, upTo: difficulty)!
        }

        // Todos os sinais podem não bastar: imprime números até bastar.
        while case let open = undecided(difficulty), !open.isEmpty {
            try Task.checkCancellation()
            let cell = random.element(of: open)!
            givens[cell] = solution[cell]
        }
        // Tira tudo o que não faz falta, primeiro os números, que mostram menos do jogo. Continuar dedutível já
        // prova que a solução é única, porque cada dedução vale em todas as soluções.
        for cell in random.shuffled(givens.indices) where givens[cell] != 0 {
            try Task.checkCancellation()
            givens[cell] = 0
            if !undecided(difficulty).isEmpty { givens[cell] = solution[cell] }
        }
        // No difícil, enxuga primeiro com o raciocínio médio. Ir até o mínimo pediria suposições demais, uma atrás da
        // outra: para quando o médio já deixa um terço das casas em aberto.
        for level in difficulty == .hard ? [.medium, .hard] : [difficulty] {
            for index in random.shuffled(signs.indices) where signs[index] != nil {
                try Task.checkCancellation()
                if level == .hard, undecided(.medium).count * 3 >= side * side { break }
                let sign = signs[index]
                signs[index] = nil
                if !undecided(level).isEmpty { signs[index] = sign }
            }
        }

        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = LatinDifficulty(rawValue: difficulty.rawValue - 1),
           undecided(easier).count * 6 < side * side { return nil }
        // Conferência final: a busca completa, que não usa grupos de casas nem suposições.
        guard let board = UnequalBoard(side: side, givens: givens, signs: signs),
              LatinSolver.solutions(of: board.puzzle.0) == .unique(solution)
        else { return nil }
        return board
    }
}
