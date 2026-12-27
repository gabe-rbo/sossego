import SuiteCore

enum SignpostGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: SignpostOptions, seed: UInt64) throws -> SignpostBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: SignpostOptions, random: inout SeededGenerator) throws -> SignpostBoard? {
        let size = GridSize(rows: options.size.rawValue, columns: options.size.rawValue), difficulty = options.difficulty
        guard let path = path(size, &random) else { return nil }
        var arrows: [SignpostArrow?] = Array(repeating: nil, count: size.count), numbers: [Int?] = Array(repeating: nil, count: size.count)
        for (place, cell) in path.enumerated() {
            numbers[cell] = place + 1
            if place + 1 < path.count { arrows[cell] = SignpostArrow(from: size.point(cell), to: size.point(path[place + 1])) }
        }
        let full = SignpostBoard(size: size, arrows: arrows, numbers: numbers)!
        func undecided(_ level: SignpostDifficulty) -> Int { SignpostSolver.undecided(full.with(numbers: numbers), upTo: level)! }

        // Apaga os números que não fazem falta, menos o primeiro e o último. Continuar dedutível já prova que a solução é
        // única, porque cada dedução vale em todas as soluções. No difícil, enxuga primeiro com o raciocínio médio e para
        // quando ele já deixa metade das ligações por fazer.
        for level in difficulty == .hard ? [.medium, .hard] : [difficulty] {
            for cell in random.shuffled(path.dropFirst().dropLast()) where numbers[cell] != nil {
                try Task.checkCancellation()
                if level == .hard, undecided(.medium) * 2 >= size.count { break }
                let number = numbers[cell]
                numbers[cell] = nil
                if undecided(level) > 0 { numbers[cell] = number }
            }
        }

        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = SignpostDifficulty(rawValue: difficulty.rawValue - 1), undecided(easier) * 6 < size.count { return nil }
        // Conferência final: a busca completa, que não conta casas nem compara suposições.
        let board = full.with(numbers: numbers)
        guard case .unique = SignpostSolver.solutions(of: board) else { return nil }
        return board
    }

    /// Um caminho por todas as casas, em passos retos ou diagonais de qualquer tamanho.
    ///
    /// Anda ao acaso; quando não há casa livre à vista, a ponta se liga a uma casa do próprio caminho e o pedaço
    /// depois dela passa a ser percorrido ao contrário, o que muda a ponta de lugar.
    private static func path(_ size: GridSize, _ random: inout SeededGenerator) -> [Int]? {
        let views = size.points.map { start in
            size.points.filter { SignpostArrow(from: start, to: $0) != nil }.map(size.index)
        }
        var path = [random.int(below: size.count)]
        var visited = Set(path)
        for _ in 0..<size.count * 40 {
            if path.count == size.count { return path }
            let free = views[path.last!].filter { !visited.contains($0) }
            // Prefere as casas próximas às vezes, para as setas não ficarem todas compridas.
            if let next = random.element(of: free) {
                let near = free.filter { max(abs(size.point($0).row - size.point(path.last!).row), abs(size.point($0).column - size.point(path.last!).column)) <= 2 }
                let choice = random.chance(1, in: 2) ? random.element(of: near) ?? next : next
                path.append(choice)
                visited.insert(choice)
            } else {
                let turn = random.element(of: path.dropLast(2).indices.filter { views[path.last!].contains(path[$0]) })
                guard let turn else { return nil }
                path[(turn + 1)...].reverse()
            }
        }
        return nil
    }
}
