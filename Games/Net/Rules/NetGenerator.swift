import SuiteCore

enum NetGenerator {
    /// Quantas vezes se refaz a parte indefinida de uma rede antes de sortear outra.
    private static let repairs = 60

    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func start(options: NetOptions, seed: UInt64) throws -> NetState {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let pieces = try attempt(options: options, random: &random) {
                return shuffled(pieces, side: options.size.rawValue, random: &random)
            }
        }
    }

    private static func attempt(options: NetOptions, random: inout SeededGenerator) throws -> [NetPiece]? {
        let size = GridSize(rows: options.size.rawValue, columns: options.size.rawValue)
        guard var tree = tree(size, random: &random) else { return nil }
        for _ in 0..<repairs {
            try Task.checkCancellation()
            let board = NetBoard(size: size, pieces: tree)!
            var position = NetPosition(board)
            guard position.deduceAll(upTo: options.difficulty) else { return nil }
            if position.isComplete {
                // Tudo deduzido já prova que a solução é única. A busca completa confirma por outro caminho.
                guard isDemanding(board, options.difficulty),
                      NetSolver.difficulty(of: board) == options.difficulty,
                      case .unique(tree) = NetSolver.solutions(of: board)
                else { return nil }
                return tree
            }
            let open = position.choices.map { $0.count > 1 }
            for _ in 0..<(1 + position.undecided / 8) { rewire(&tree, size, where: open, random: &random) }
        }
        return nil
    }

    /// O nível anterior precisa deixar em aberto ao menos um sexto do tabuleiro. Sem isso, muitos tabuleiros
    /// difíceis só pediriam uma suposição no fim.
    private static func isDemanding(_ board: NetBoard, _ difficulty: NetDifficulty) -> Bool {
        guard let easier = NetDifficulty(rawValue: difficulty.rawValue - 1) else { return true }
        var position = NetPosition(board)
        return position.deduceAll(upTo: easier) && position.undecided * 6 >= board.size.count
    }

    /// Uma árvore ao acaso que passa por todas as casas, sem cruzes. `nil` se alguma casa ficou cercada.
    private static func tree(_ size: GridSize, random: inout SeededGenerator) -> [NetPiece]? {
        var pieces = Array(repeating: NetPiece(), count: size.count)
        let start = size.point(random.int(below: size.count))
        var frontier: [(cell: GridPoint, direction: GridDirection)] = []
        func open(_ cell: GridPoint) {
            for direction in GridDirection.allCases where size.contains(cell.moved(direction)) {
                frontier.append((cell, direction))
            }
        }
        open(start)
        var reached = 1
        while !frontier.isEmpty {
            let index = random.int(below: frontier.count)
            frontier.swapAt(index, frontier.count - 1)
            let (cell, direction) = frontier.removeLast()
            let next = cell.moved(direction)
            guard next != start, pieces[size.index(next)].isEmpty, pieces[size.index(cell)].armCount < 3 else { continue }
            pieces[size.index(cell)].insert(NetPiece(direction))
            pieces[size.index(next)].insert(NetPiece(direction.opposite))
            reached += 1
            open(next)
        }
        return reached == size.count ? pieces : nil
    }

    /// Tira um ramo da parte indefinida e liga as duas metades em outro lugar dela.
    private static func rewire(
        _ tree: inout [NetPiece], _ size: GridSize, where open: [Bool], random: inout SeededGenerator
    ) {
        func sides(_ isIncluded: (Int, Int, GridDirection) -> Bool) -> [(cell: Int, other: Int, direction: GridDirection)] {
            size.points.flatMap { cell in
                [GridDirection.right, .down].compactMap { direction in
                    let next = cell.moved(direction)
                    guard size.contains(next) else { return nil }
                    let (a, b) = (size.index(cell), size.index(next))
                    return isIncluded(a, b, direction) ? (a, b, direction) : nil
                }
            }
        }
        guard let cut = random.element(of: sides { a, b, direction in
            (open[a] || open[b]) && tree[a].reaches(direction)
        }) else { return }
        let original = tree
        tree[cut.cell].remove(NetPiece(cut.direction))
        tree[cut.other].remove(NetPiece(cut.direction.opposite))

        var isInFirstHalf = Array(repeating: false, count: tree.count)
        var frontier = [cut.cell]
        isInFirstHalf[cut.cell] = true
        while let index = frontier.popLast() {
            for direction in tree[index].arms {
                let next = size.index(size.point(index).moved(direction))
                if !isInFirstHalf[next] {
                    isInFirstHalf[next] = true
                    frontier.append(next)
                }
            }
        }
        guard let link = random.element(of: sides { a, b, _ in
            isInFirstHalf[a] != isInFirstHalf[b] && (open[a] || open[b]) && (a, b) != (cut.cell, cut.other)
                && tree[a].armCount < 3 && tree[b].armCount < 3
        }) else {
            tree = original
            return
        }
        tree[link.cell].insert(NetPiece(link.direction))
        tree[link.other].insert(NetPiece(link.direction.opposite))
    }

    /// Gira cada peça ao acaso, sem deixar o jogo já resolvido.
    private static func shuffled(_ pieces: [NetPiece], side: Int, random: inout SeededGenerator) -> NetState {
        while true {
            let turned = pieces.map { $0.turned(random.int(below: 4)) }
            let state = NetState(size: GridSize(rows: side, columns: side), pieces: turned)!
            if !NetRules.status(of: state).isFinished { return state }
        }
    }
}
