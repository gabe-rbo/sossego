import LatinKit
import SuiteCore

enum TowersGenerator {
    /// Tenta até conseguir um enunciado que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: TowersOptions, seed: UInt64) throws -> TowersBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: TowersOptions, random: inout SeededGenerator) throws -> TowersBoard? {
        let side = options.size.rawValue, difficulty = options.difficulty
        let solution = randomLatinSquare(side: side, &random)
        var givens = Array(repeating: 0, count: side * side)
        var clues: [Int?] = Array(repeating: nil, count: side * 4)
        let blank = TowersBoard(side: side, clues: clues)!
        for index in clues.indices {
            clues[index] = TowersBoard.visibleCount(blank.sightline(ofClue: index).map { solution[$0] })
        }
        func undecided(_ difficulty: LatinDifficulty) -> [Int] {
            LatinSolver.undecided(TowersBoard(side: side, givens: givens, clues: clues)!.puzzle.0, upTo: difficulty)!
        }

        // Todas as pistas podem não bastar: imprime alturas até bastar.
        while case let open = undecided(difficulty), !open.isEmpty {
            try Task.checkCancellation()
            let cell = random.element(of: open)!
            givens[cell] = solution[cell]
        }
        // Tira tudo o que não faz falta, primeiro as alturas, que mostram menos do jogo. Continuar dedutível já
        // prova que a solução é única, porque cada dedução vale em todas as soluções.
        for cell in random.shuffled(givens.indices) where givens[cell] != 0 {
            try Task.checkCancellation()
            givens[cell] = 0
            if !undecided(difficulty).isEmpty { givens[cell] = solution[cell] }
        }
        for index in random.shuffled(clues.indices) {
            try Task.checkCancellation()
            let clue = clues[index]
            clues[index] = nil
            if !undecided(difficulty).isEmpty { clues[index] = clue }
        }

        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = LatinDifficulty(rawValue: difficulty.rawValue - 1),
           undecided(easier).count * 6 < side * side { return nil }
        // Conferência final: a busca completa, que não usa grupos de casas nem suposições.
        guard let board = TowersBoard(side: side, givens: givens, clues: clues),
              LatinSolver.solutions(of: board.puzzle.0) == .unique(solution)
        else { return nil }
        return board
    }
}
