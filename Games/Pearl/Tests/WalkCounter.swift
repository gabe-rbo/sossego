import PearlRules
import SuiteCore

/// Outro contador, que não divide código nem ideia com o solucionador: sai de uma pérola e anda de casa em casa,
/// conferindo cada pérola assim que o passo seguinte a ela fica conhecido. Serve para tabuleiros pequenos.
struct WalkCounter {
    private let size: GridSize
    private let pearls: [Pearl?]
    private let total: Int
    private var path: [GridPoint]
    private var visited: [Bool]
    private var count = 0

    static func count(_ board: PearlBoard) -> Int {
        guard let start = board.size.points.first(where: { board.pearl(at: $0) != nil }) else { return -1 }
        var counter = WalkCounter(board, start)
        counter.walk(met: 1)
        // Cada laço aparece uma vez em cada sentido.
        return counter.count / 2
    }

    private init(_ board: PearlBoard, _ start: GridPoint) {
        size = board.size
        pearls = board.pearls
        total = board.pearls.count { $0 != nil }
        path = [start]
        visited = Array(repeating: false, count: size.count)
        visited[size.index(start)] = true
    }

    private func turns(_ a: GridPoint, _ c: GridPoint) -> Bool { a.row != c.row && a.column != c.column }

    /// Confere a pérola do meio de cinco casas seguidas do laço.
    private func isFine(_ a: GridPoint, _ b: GridPoint, _ c: GridPoint, _ d: GridPoint, _ e: GridPoint) -> Bool {
        switch pearls[size.index(c)] {
        case nil: true
        case .white: !turns(b, d) && (turns(a, c) || turns(c, e))
        case .black: turns(b, d) && !turns(a, c) && !turns(c, e)
        }
    }

    private mutating func walk(met: Int) {
        let n = path.count
        if n >= 5, !isFine(path[n - 5], path[n - 4], path[n - 3], path[n - 2], path[n - 1]) { return }
        for next in size.neighbors(of: path[n - 1]) {
            if next == path[0], n >= 4, met == total {
                // Fecha a volta e confere as quatro pérolas que ainda dependiam dela.
                let ring = Array(path.suffix(4)) + Array(path.prefix(4))
                if (0..<4).allSatisfy({ isFine(ring[$0], ring[$0 + 1], ring[$0 + 2], ring[$0 + 3], ring[$0 + 4]) }) {
                    count += 1
                }
            }
            let index = size.index(next)
            guard !visited[index] else { continue }
            visited[index] = true
            path.append(next)
            walk(met: met + (pearls[index] == nil ? 0 : 1))
            path.removeLast()
            visited[index] = false
        }
    }
}
