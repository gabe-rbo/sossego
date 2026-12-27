import GraphKit
import SuiteCore

enum BridgesGenerator {
    /// Quantas vezes se muda a parte indefinida de um tabuleiro antes de sortear outro.
    private static let repairs = 60

    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: BridgesOptions, seed: UInt64) throws -> BridgesBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: BridgesOptions, random: inout SeededGenerator) throws -> BridgesBoard? {
        let size = GridSize(rows: options.size.rawValue, columns: options.size.rawValue)
        // Entre um quarto e um quinto e meio das casas.
        let target = size.count * (22 + random.int(below: 5)) / 100
        guard let (islands, bridges) = archipelago(size, islands: target, random: &random) else { return nil }

        // Só as posições importam para saber quais ligações existem; os números vêm das pontes.
        var counts = Array(repeating: 0, count: size.count)
        for island in islands { counts[size.index(island)] = 1 }
        let layout = BridgesBoard(size: size, counts: counts)!
        var solution = layout.links.map { bridges[$0] ?? 0 }
        for link in solution.indices where canBuild(link, layout, solution) && random.chance(1, in: 4) {
            solution[link] = 1 + random.int(below: 2)
        }

        for _ in 0..<repairs {
            try Task.checkCancellation()
            let board = numbered(layout, solution)
            var position = BridgesPosition(board)
            guard position.deduceAll(upTo: options.difficulty) else { return nil }
            if position.isComplete {
                // Tudo deduzido já prova que a solução é única. A busca completa confirma por outro caminho.
                guard isDemanding(board, options.difficulty),
                      BridgesSolver.difficulty(of: board) == options.difficulty,
                      case .unique(solution) = BridgesSolver.solutions(of: board)
                else { return nil }
                return board
            }
            let open = solution.indices.filter { position.low[$0] < position.high[$0] }
            for _ in 0..<(1 + open.count / 8) {
                rebuild(random.element(of: open)!, &solution, layout, random: &random)
            }
        }
        return nil
    }

    /// O nível anterior precisa deixar em aberto ao menos um sexto das ligações. Sem isso, muitos tabuleiros
    /// difíceis só pediriam uma suposição no fim.
    private static func isDemanding(_ board: BridgesBoard, _ difficulty: BridgesDifficulty) -> Bool {
        guard let easier = BridgesDifficulty(rawValue: difficulty.rawValue - 1) else { return true }
        var position = BridgesPosition(board)
        return position.deduceAll(upTo: easier) && position.undecided * 6 >= board.links.count
    }

    /// Cresce um arquipélago ligado: cada ilha nova nasce no fim de uma ponte que sai de outra.
    /// Ilhas nunca encostam umas nas outras. `nil` se não couberam todas ou se sobrou uma margem vazia.
    private static func archipelago(
        _ size: GridSize, islands target: Int, random: inout SeededGenerator
    ) -> (islands: [GridPoint], bridges: [BridgesLink: Int])? {
        var isIsland = Array(repeating: false, count: size.count)
        var isBridge = isIsland
        var islands = [random.element(of: size.points)!]
        isIsland[size.index(islands[0])] = true
        var ends: [(GridPoint, GridPoint, Int)] = []

        for _ in 0..<target * 40 where islands.count < target {
            let from = random.element(of: islands)!
            let direction = random.element(of: GridDirection.allCases)!
            var places: [GridPoint] = []
            var next = from.moved(direction)
            while size.contains(next), !isIsland[size.index(next)], !isBridge[size.index(next)] {
                if !size.neighbors(of: next).contains(where: { isIsland[size.index($0)] }) { places.append(next) }
                next = next.moved(direction)
            }
            guard let island = random.element(of: places) else { continue }
            for water in from.path(to: island).dropLast() { isBridge[size.index(water)] = true }
            isIsland[size.index(island)] = true
            islands.append(island)
            ends.append((min(from, island), max(from, island), random.chance(2, in: 5) ? 2 : 1))
        }
        let (rows, columns) = (islands.map(\.row), islands.map(\.column))
        guard islands.count == target, rows.min() == 0, rows.max() == size.rows - 1,
              columns.min() == 0, columns.max() == size.columns - 1
        else { return nil }
        let bridges = ends.map { (BridgesLink(start: $0.0, end: $0.1), $0.2) }
        return (islands, Dictionary(uniqueKeysWithValues: bridges))
    }

    /// Se a ligação está vazia e nenhuma ponte passa por cima dela.
    private static func canBuild(_ link: Int, _ layout: BridgesBoard, _ solution: [Int]) -> Bool {
        solution[link] == 0 && layout.crossings[link].allSatisfy { solution[$0] == 0 }
    }

    /// Troca o número de pontes de uma ligação sem separar o arquipélago nem cruzar pontes.
    private static func rebuild(
        _ link: Int, _ solution: inout [Int], _ layout: BridgesBoard, random: inout SeededGenerator
    ) {
        if solution[link] == 0 {
            if canBuild(link, layout, solution) { solution[link] = 1 + random.int(below: 2) }
            return
        }
        var without = solution
        without[link] = 0
        if random.chance(1, in: 2), isConnected(layout, without) { solution = without } else { solution[link] = 3 - solution[link] }
    }

    private static func isConnected(_ layout: BridgesBoard, _ solution: [Int]) -> Bool {
        var groups = DisjointSets(count: layout.size.count)
        for (link, bridges) in zip(layout.links, solution) where bridges > 0 {
            groups.join(layout.size.index(link.start), layout.size.index(link.end))
        }
        return groups.size(of: layout.size.index(layout.islands[0])) == layout.islands.count
    }

    private static func numbered(_ layout: BridgesBoard, _ solution: [Int]) -> BridgesBoard {
        var counts = Array(repeating: 0, count: layout.size.count)
        for (link, bridges) in zip(layout.links, solution) {
            counts[layout.size.index(link.start)] += bridges
            counts[layout.size.index(link.end)] += bridges
        }
        return BridgesBoard(size: layout.size, counts: counts)!
    }
}
