import GraphKit
import SuiteCore

enum SlantGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: SlantOptions, seed: UInt64) throws -> SlantBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: SlantOptions, random: inout SeededGenerator) throws -> SlantBoard? {
        let size = GridSize(rows: options.size.rawValue, columns: options.size.rawValue)
        let full = numbered(size, filling(size, random: &random))
        var constraints = SlantConstraints(full)
        guard SlantSolver.solves(constraints, upTo: options.difficulty) else { return nil }

        // Apaga cada número que não faz falta. Continuar dedutível já prova que a solução é única,
        // porque cada dedução vale em todas as soluções.
        for i in random.shuffled(constraints.clues.indices) {
            try Task.checkCancellation()
            let clue = constraints.clues[i]
            constraints.clues[i] = nil
            if !SlantSolver.solves(constraints, upTo: options.difficulty) { constraints.clues[i] = clue }
        }

        // Conferência final: a busca completa, que não depende das técnicas médias e difíceis, confirma a unicidade.
        guard let board = SlantBoard(size: size, clues: constraints.clues),
              SlantSolver.difficulty(of: board) == options.difficulty,
              case .unique = SlantSolver.solutions(of: board)
        else { return nil }
        return board
    }

    /// Preenche as casas em ordem sorteada, trocando a diagonal que fecharia um laço.
    ///
    /// Nunca trava: se as duas diagonais de uma casa fechassem laços, os dois caminhos já prontos entre
    /// cantos opostos teriam de se cruzar, o que é impossível no plano.
    private static func filling(_ size: GridSize, random: inout SeededGenerator) -> [SlantSlope] {
        let corners = GridSize(rows: size.rows + 1, columns: size.columns + 1)
        var links = DisjointSets(count: corners.count)
        var slopes = Array(repeating: SlantSlope.falling, count: size.count)
        for cell in random.shuffled(size.points) {
            var slope: SlantSlope = random.chance(1, in: 2) ? .falling : .rising
            for _ in 0..<2 {
                let (a, b) = SlantBoard.ends(of: slope, in: cell)
                if links.join(corners.index(a), corners.index(b)) { break }
                slope = slope.opposite
            }
            slopes[size.index(cell)] = slope
        }
        return slopes
    }

    private static func numbered(_ size: GridSize, _ slopes: [SlantSlope]) -> SlantBoard {
        let blank = SlantBoard(size: size, clues: Array(repeating: nil, count: (size.rows + 1) * (size.columns + 1)))!
        let clues = blank.corners.points.map { corner in
            blank.cells(around: corner).count { slopes[size.index($0.cell)] == $0.touching }
        }
        return SlantBoard(size: size, clues: clues)!
    }
}
