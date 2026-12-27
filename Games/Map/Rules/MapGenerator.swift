import SuiteCore

enum MapGenerator {
    /// Tenta até conseguir um mapa que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: MapOptions, seed: UInt64) throws -> MapBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: MapOptions, random: inout SeededGenerator) throws -> MapBoard? {
        let size = options.size.paper, count = options.size.rawValue
        guard let cells = try MapDraft.regions(size, count: count, random: &random),
              let blank = MapBoard(size: size, cells: cells, givens: Array(repeating: nil, count: count))
        else { return nil }
        // O desenho é a parte cara: vale tentar várias pinturas nele antes de trocar.
        for _ in 0..<20 {
            if let board = try painted(blank, options, random: &random) { return board }
        }
        return nil
    }

    private static func painted(_ blank: MapBoard, _ options: MapOptions, random: inout SeededGenerator) throws -> MapBoard? {
        guard let solution = coloring(of: blank, random: &random) else { return nil }
        // Apaga cada cor que não faz falta. Continuar dedutível já prova que a solução é única, porque cada dedução
        // vale em todas as soluções.
        var givens = solution.map(Optional.some)
        for region in random.shuffled(givens.indices) {
            try Task.checkCancellation()
            givens[region] = nil
            if MapSolver.undecided(blank.with(givens: givens), upTo: options.difficulty) != 0 { givens[region] = solution[region] }
        }

        let result = blank.with(givens: givens)
        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = MapDifficulty(rawValue: options.difficulty.rawValue - 1),
           MapSolver.undecided(result, upTo: easier)! * 6 < blank.regionCount { return nil }
        // Conferência final: a busca completa, que não usa grupos de regiões nem suposições.
        guard MapSolver.solutions(of: result) == .unique(solution) else { return nil }
        return result
    }

    /// Uma pintura ao acaso com quatro cores. Todo mapa plano tem uma; se a busca se perder, o mapa é trocado.
    private static func coloring(of board: MapBoard, random: inout SeededGenerator) -> [MapColor]? {
        var nodesLeft = 2_000
        func explore(_ start: MapPosition) -> [MapColor]? {
            nodesLeft -= 1
            var position = start
            guard nodesLeft > 0, position.propagate() else { return nil }
            guard let region = position.branchingRegion else { return position.colors.compactMap(\.self) }
            for color in random.shuffled(position.candidates[region].colors) {
                var branch = position
                branch.paint(color, at: region)
                if let found = explore(branch) { return found }
            }
            return nil
        }
        return explore(MapPosition(board))
    }
}

/// O desenho das regiões no papel quadriculado.
struct MapDraft {
    private let size: GridSize
    private let count: Int
    private var cells: [Int]

    /// Devolve `nil` quando o acerto do desenho não chega ao fim.
    static func regions(_ size: GridSize, count: Int, random: inout SeededGenerator) throws -> [Int]? {
        var draft = MapDraft(size, count, random: &random)
        guard try draft.tidy(random: &random) else { return nil }
        var order: [Int: Int] = [:]
        return draft.cells.map { region in
            if order[region] == nil { order[region] = order.count }
            return order[region]!
        }
    }

    /// Espalha um ponto de partida por região e deixa todas crescerem ao acaso.
    private init(_ size: GridSize, _ count: Int, random: inout SeededGenerator) {
        self.size = size
        self.count = count
        cells = Array(repeating: -1, count: size.count)
        var starts: [GridPoint] = []
        // Começa pedindo os pontos longe uns dos outros e aceita distâncias menores até caberem todos.
        var gap = size.count / count
        while starts.count < count {
            for point in random.shuffled(size.points) where starts.count < count {
                let isFar = starts.allSatisfy {
                    ($0.row - point.row) * ($0.row - point.row) + ($0.column - point.column) * ($0.column - point.column) >= gap
                }
                if isFar { starts.append(point) }
            }
            gap -= 1
        }
        for (region, start) in starts.enumerated() { cells[size.index(start)] = region }
        var frontier = starts
        while !frontier.isEmpty {
            let pick = random.int(below: frontier.count)
            let point = frontier[pick]
            let free = size.neighbors(of: point).filter { cells[size.index($0)] < 0 }
            guard let next = random.element(of: free) else {
                frontier.swapAt(pick, frontier.count - 1)
                frontier.removeLast()
                continue
            }
            cells[size.index(next)] = cells[size.index(point)]
            frontier.append(next)
        }
    }

    // MARK: Acerto

    /// Lugares que deixariam dúvida ao olhar: quatro regiões em uma quina, fronteiras curtas demais para se verem,
    /// regiões minúsculas ou presas dentro de uma só.
    private func flaws() -> [GridPoint] {
        var result: [GridPoint] = []
        for row in 0..<size.rows - 1 {
            for column in 0..<size.columns - 1 {
                let (a, b) = (cells[row * size.columns + column], cells[row * size.columns + column + 1])
                let (c, d) = (cells[(row + 1) * size.columns + column], cells[(row + 1) * size.columns + column + 1])
                if a != b, b != d, d != c, c != a { result.append(GridPoint(row, column)) }
            }
        }
        var lengths: [Int: Int] = [:], places: [Int: GridPoint] = [:]
        for index in cells.indices {
            let point = size.point(index)
            for other in [point.moved(.right), point.moved(.down)] where size.contains(other) {
                let (a, b) = (cells[index], cells[size.index(other)])
                guard a != b else { continue }
                let key = min(a, b) * count + max(a, b)
                lengths[key, default: 0] += 1
                places[key] = point
            }
        }
        for (key, length) in lengths.sorted(by: { $0.key < $1.key }) where length < 2 { result.append(places[key]!) }
        var areas = Array(repeating: 0, count: count), degrees = areas
        for region in cells { areas[region] += 1 }
        for key in lengths.keys {
            degrees[key / count] += 1
            degrees[key % count] += 1
        }
        for region in 0..<count where areas[region] < 4 || degrees[region] < 2 {
            result.append(size.point(cells.firstIndex(of: region)!))
        }
        return result
    }

    /// Passa quadradinhos de uma região para a vizinha, perto dos defeitos, enquanto eles não aumentarem.
    private mutating func tidy(random: inout SeededGenerator) throws -> Bool {
        var flaws = flaws()
        for round in 0..<6_000 {
            if round % 64 == 0 { try Task.checkCancellation() }
            guard let flaw = random.element(of: flaws) else { return true }
            let point = GridPoint(flaw.row - 1 + random.int(below: 4), flaw.column - 1 + random.int(below: 4))
            guard size.contains(point) else { continue }
            let index = size.index(point), old = cells[index]
            let others = size.neighbors(of: point).map { cells[size.index($0)] }.filter { $0 != old }
            guard let new = random.element(of: others), staysWhole(without: point) else { continue }
            cells[index] = new
            let rest = self.flaws()
            if rest.count <= flaws.count { flaws = rest } else { cells[index] = old }
        }
        return false
    }

    /// Se a região continua inteira, e com algum quadradinho, depois de perder este.
    private func staysWhole(without point: GridPoint) -> Bool {
        let region = cells[size.index(point)]
        let total = cells.count { $0 == region } - 1
        guard let start = size.neighbors(of: point).first(where: { cells[size.index($0)] == region }) else { return false }
        var reached: Set = [start, point], queue = [start]
        while let current = queue.popLast() {
            for next in size.neighbors(of: current) where cells[size.index(next)] == region && reached.insert(next).inserted {
                queue.append(next)
            }
        }
        return reached.count - 1 == total
    }
}
