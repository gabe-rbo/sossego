import SuiteCore

enum SinglesGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: SinglesOptions, seed: UInt64) throws -> SinglesBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options, random: &random) { return board }
        }
    }

    private static func attempt(_ options: SinglesOptions, random: inout SeededGenerator) throws -> SinglesBoard? {
        let side = options.size.rawValue, size = GridSize(rows: side, columns: side)
        let blank = SinglesBoard(size: size, numbers: Array(repeating: 1, count: size.count))!
        let isShaded = shading(blank, random: &random)
        var numbers = latin(side, random: &random)

        // Debaixo de cada riscada vai um número que já está à vista na linha ou na coluna.
        let choices = numbers.indices.map { cell -> [Int] in
            guard isShaded[cell] else { return [] }
            return numbers.indices.filter { other in
                !isShaded[other] && (other / side == cell / side || other % side == cell % side)
            }.map { numbers[$0] }
        }
        for cell in numbers.indices where isShaded[cell] { numbers[cell] = random.element(of: choices[cell])! }

        // Troca, um a um, os números riscados onde o raciocínio para.
        for _ in 0..<side * 6 {
            try Task.checkCancellation()
            let board = SinglesBoard(size: size, numbers: numbers)!
            var position = SinglesPosition(board)
            _ = position.deduceAll(upTo: options.difficulty)
            guard position.openCount > 0 else { return accepts(board, options.difficulty) ? board : nil }
            let open = numbers.indices.filter { isShaded[$0] && position.marks[$0] == .empty }
            let cell = random.element(of: open.isEmpty ? numbers.indices.filter { isShaded[$0] } : open)!
            numbers[cell] = random.element(of: choices[cell])!
        }
        return nil
    }

    private static func accepts(_ board: SinglesBoard, _ difficulty: SinglesDifficulty) -> Bool {
        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = SinglesDifficulty(rawValue: difficulty.rawValue - 1),
           SinglesSolver.undecided(board, upTo: easier) ?? 0 < board.numbers.count / 6 { return false }
        // Conferência final: a busca completa, que não usa as técnicas dos níveis médio e difícil.
        if case .unique = SinglesSolver.solutions(of: board) { return true }
        return false
    }

    /// Risca casas ao acaso enquanto couber alguma sem encostar em outra nem separar o resto.
    private static func shading(_ board: SinglesBoard, random: inout SeededGenerator) -> [Bool] {
        let neighbors = board.neighbors
        var result = Array(repeating: false, count: board.numbers.count)
        for cell in random.shuffled(result.indices) where !neighbors[cell].contains(where: { result[$0] }) {
            result[cell] = true
            if !SinglesAnalysis.isConnected(result, neighbors) { result[cell] = false }
        }
        return result
    }

    /// Um quadrado sem repetição em linha nem coluna, com as linhas, as colunas e os números embaralhados.
    private static func latin(_ side: Int, random: inout SeededGenerator) -> [Int] {
        let rows = random.shuffled(0..<side), columns = random.shuffled(0..<side), numbers = random.shuffled(1...side)
        return rows.flatMap { row in columns.map { numbers[(row + $0) % side] } }
    }
}
