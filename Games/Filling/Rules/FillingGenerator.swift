import SuiteCore

enum FillingGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: FillingOptions, seed: UInt64) throws -> FillingBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        let size = GridSize(rows: options.size.rawValue, columns: options.size.rawValue)
        let neighbors = FillingBoard(size: size, givens: Array(repeating: 0, count: size.count))!.neighbors
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options.difficulty, size, neighbors, random: &random) { return board }
        }
    }

    private static func attempt(
        _ difficulty: FillingDifficulty, _ size: GridSize, _ neighbors: [[Int]], random: inout SeededGenerator
    ) throws -> FillingBoard? {
        guard var givens = filled(neighbors, random: &random) else { return nil }
        func undecided(_ level: FillingDifficulty) -> Int {
            var position = FillingPosition(size, givens)
            // Os números vêm de um tabuleiro completo: não há absurdo a achar.
            _ = position.deduceAll(upTo: level)
            return position.openCount
        }

        // Apaga os números que não fazem falta. Continuar dedutível já prova que a solução é única, porque cada dedução
        // vale em todas as soluções. No difícil, para quando o raciocínio médio já deixa um terço das casas em aberto:
        // ir até o mínimo pediria suposições demais, uma atrás da outra.
        for cell in random.shuffled(givens.indices) {
            try Task.checkCancellation()
            if difficulty == .hard, undecided(.medium) * 3 >= givens.count { break }
            let number = givens[cell]
            givens[cell] = 0
            // Recuperar este número basta: com ele, o resto já se deduzia.
            var position = FillingPosition(size, givens)
            _ = position.deduceAll(upTo: difficulty, until: cell)
            if !position.isDecided(cell) { givens[cell] = number }
        }

        // Ao menos duas em cada cinco casas ficam para o jogador, senão a partida começa quase pronta.
        guard givens.count(where: { $0 == 0 }) * 5 >= givens.count * 2 else { return nil }
        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = FillingDifficulty(rawValue: difficulty.rawValue - 1), undecided(easier) * 6 < givens.count { return nil }
        // Conferência final: a busca completa, que não usa as técnicas dos níveis médio e difícil.
        let board = FillingBoard(size: size, givens: givens)!
        guard case .unique = FillingSolver.solutions(of: board) else { return nil }
        return board
    }

    /// Divide o tabuleiro em regiões ao acaso, sem duas vizinhas do mesmo tamanho, e escreve o tamanho em cada casa.
    private static func filled(_ neighbors: [[Int]], random: inout SeededGenerator) -> [Int]? {
        var region = Array(neighbors.indices), cells = neighbors.indices.map { [$0] }
        func around(_ owner: Int) -> [Int] {
            Set(cells[owner].flatMap { neighbors[$0] }.map { region[$0] }).subtracting([owner]).sorted()
        }
        /// Junta a uma vizinha ao acaso, se alguma couber.
        func merge(_ owner: Int) -> Bool {
            let fits = around(owner).filter { cells[$0].count + cells[owner].count <= FillingBoard.highest }
            guard let other = random.element(of: fits) else { return false }
            for cell in cells[other] { region[cell] = owner }
            cells[owner] += cells[other]
            cells[other] = []
            return true
        }
        // Primeiro, regiões de bom tamanho.
        for _ in 0..<neighbors.count where cells.count(where: { !$0.isEmpty }) * 4 > neighbors.count {
            _ = merge(random.element(of: cells.indices.filter { !cells[$0].isEmpty && cells[$0].count < 5 })!)
        }
        // Depois, desfaz os empates: junta uma das duas a outra, ou a desmancha.
        for _ in 0..<neighbors.count * 10 {
            let tied = cells.indices.filter { owner in
                !cells[owner].isEmpty && around(owner).contains { cells[$0].count == cells[owner].count }
            }
            guard let owner = random.element(of: tied) else { return region.map { cells[$0].count } }
            if !merge(owner) {
                let loose = cells[owner]
                cells[owner] = []
                for cell in loose {
                    region[cell] = cell
                    cells[cell] = [cell]
                }
            }
        }
        return nil
    }
}
