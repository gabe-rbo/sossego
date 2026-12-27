import SuiteCore

enum PegsGenerator {
    static func start(options: PegsOptions, seed: UInt64) throws -> PegsState {
        var random = SeededGenerator(seed: seed ^ UInt64(options.shape.rawValue) << 56)
        guard options.shape.isDrawn else {
            let board = board(options.shape), openings = openings(options.shape)
            let empty = options.opening == .usual ? openings[0] : random.element(of: openings)!
            return PegsState(board: board, start: board.full & ~(1 << board.hole(at: empty)!))!
        }
        while true {
            try Task.checkCancellation()
            if let state = drawn(options.shape, random: &random) { return state }
        }
    }

    static func board(_ shape: PegsShape) -> PegsBoard {
        let rows = switch shape {
        case .octagon: ["  ooo  ", " ooooo ", "ooooooo", "ooooooo", "ooooooo", " ooooo ", "  ooo  "]
        case .diamond: ["    o    ", "   ooo   ", "  ooooo  ", " ooooooo ", "ooooooooo", " ooooooo ", "  ooooo  ", "   ooo   ", "    o    "]
        case .bigCross: Array(repeating: "   ooo   ", count: 3) + Array(repeating: "ooooooooo", count: 3) + Array(repeating: "   ooo   ", count: 3)
        default: ["  ooo  ", "  ooo  ", "ooooooo", "ooooooo", "ooooooo", "  ooo  ", "  ooo  "]
        }
        return PegsBoard.parse(rows)!.board
    }

    /// Os furos que podem começar vazios, o de sempre primeiro. Os testes provam que cada um tem solução.
    ///
    /// No octógono, começar pelo centro não tem: a paridade das diagonais proíbe.
    static func openings(_ shape: PegsShape) -> [GridPoint] {
        let board = board(shape), size = board.size, solver = PegsSolver(board)
        let middle = GridPoint(size.rows / 2, size.columns / 2)
        let usual = switch shape {
        case .octagon: GridPoint(0, 2)
        case .diamond: GridPoint(2, 4)
        default: middle
        }
        let all = board.holes.indices.filter { solver.parityAllowsOne(board.full & ~(1 << $0)) }.map(board.point).filter { point in
            // As pontas e o meio dos lados do losango ficam de fora: não achei solução para eles.
            shape != .diamond || [GridPoint(1, 3), GridPoint(2, 4)].contains { same(point, $0, size) }
        }
        return [usual] + all.filter { $0 != usual }
    }

    /// Se um giro ou espelho do tabuleiro leva uma casa na outra.
    static func same(_ a: GridPoint, _ b: GridPoint, _ size: GridSize) -> Bool {
        func key(_ point: GridPoint) -> [Int] {
            [min(point.row, size.rows - 1 - point.row), min(point.column, size.columns - 1 - point.column)].sorted()
        }
        return key(a) == key(b)
    }

    /// Começa pelo último pino e desfaz saltos ao acaso: cada um põe dois pinos onde não havia, abrindo furos novos se preciso.
    private static func drawn(_ shape: PegsShape, random: inout SeededGenerator) -> PegsState? {
        let side = shape == .small ? 5 : shape == .medium ? 6 : 7
        let size = GridSize(rows: side, columns: side), target = size.count * 3 / 5
        var cells = Array(repeating: Character(" "), count: size.count)
        cells[random.int(below: size.count)] = "o"
        var count = 1
        while count < target {
            var ways: [(from: Int, over: Int, to: Int)] = []
            for to in cells.indices where cells[to] == "o" {
                for direction in GridDirection.allCases {
                    let over = size.point(to).moved(direction), from = size.point(to).moved(direction, by: 2)
                    guard size.contains(from), cells[size.index(over)] != "o", cells[size.index(from)] != "o" else { continue }
                    ways.append((size.index(from), size.index(over), to))
                }
            }
            guard let way = random.element(of: ways) else { return nil }
            (cells[way.from], cells[way.over], cells[way.to]) = ("o", "o", ".")
            count += 1
        }
        // Uma forma que ocupa bem a grade e não começa com um caminho só.
        guard cells.count(where: { $0 != " " }) * 4 >= size.count * 3 else { return nil }
        let rows = (0..<side).map { String(cells[$0 * side..<($0 + 1) * side]) }
        guard let state = PegsState(rows: rows), state.legalJumps.count >= 3 else { return nil }
        return state
    }
}
