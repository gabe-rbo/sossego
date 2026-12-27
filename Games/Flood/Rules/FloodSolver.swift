import SuiteCore

/// Procura uma sequência curta de cores que deixa a grade com uma cor só.
///
/// Junta as casas vizinhas de mesma cor em manchas. Cada jogada engole todas as manchas de uma cor que encostam na
/// área, então uma posição é só o conjunto das manchas engolidas. A busca anda jogada por jogada e, em cada uma, segue
/// com as posições mais promissoras. O resultado é curto, mas não é provado como o menor.
struct FloodSolver {
    /// Um conjunto de até 256 manchas.
    typealias Patches = SIMD4<UInt64>

    private let neighbors: [Patches]
    /// Quantas casas tem cada mancha.
    private let weight: [Int]
    private let ofColor: [Patches]
    private let first: Patches
    private let all: Patches

    static let width = 300

    init(_ state: FloodState) {
        let size = state.size, cells = state.cells
        var patch = Array(repeating: -1, count: cells.count), weight: [Int] = [], colors: [Int] = []
        for index in cells.indices where patch[index] < 0 {
            var pending = [index]
            patch[index] = weight.count
            weight.append(0)
            colors.append(cells[index])
            while let index = pending.popLast() {
                weight[patch[index]] += 1
                for next in size.neighbors(of: size.point(index)).map(size.index) where patch[next] < 0 && cells[next] == cells[index] {
                    patch[next] = patch[index]
                    pending.append(next)
                }
            }
        }
        var neighbors = Array(repeating: Patches.zero, count: weight.count)
        for index in cells.indices {
            for next in size.neighbors(of: size.point(index)).map(size.index) where patch[next] != patch[index] {
                neighbors[patch[index]].insert(patch[next])
            }
        }
        var ofColor = Array(repeating: Patches.zero, count: state.colors), all = Patches.zero
        for (index, color) in colors.enumerated() {
            ofColor[color].insert(index)
            all.insert(index)
        }
        (self.neighbors, self.weight, self.ofColor, self.all) = (neighbors, weight, ofColor, all)
        first = Patches(1, 0, 0, 0)
    }

    /// Nenhuma sequência é mais curta que isto: cada jogada avança uma mancha e tira no máximo uma cor.
    var atLeast: Int {
        var reached = first, edge = neighbors[0], steps = 0
        while edge != .zero {
            reached |= edge
            edge = around(edge) & ~reached
            steps += 1
        }
        return max(steps, ofColor.count { $0 & ~first != .zero })
    }

    private func around(_ patches: Patches) -> Patches {
        var result = Patches.zero
        patches.forEach { result |= neighbors[$0] }
        return result
    }

    private struct Node {
        var taken: Patches
        /// As manchas de fora que encostam na área.
        var edge: Patches
        /// Casas engolidas e casas ao alcance da próxima jogada.
        var score: Int
        var parent: Int
        var color: Int
    }

    /// `nil` se não achou nada em até `limit` jogadas, ou se a tarefa foi cancelada.
    func solve(within limit: Int = .max, width: Int = width, reach: Int = 1) -> [Int]? {
        if first == all { return [] }
        var layers = [[Node(taken: first, edge: neighbors[0], score: 0, parent: 0, color: 0)]]
        while layers.count <= limit, !Task.isCancelled {
            var seen: Set<Patches> = [], next: [Node] = []
            for (parent, node) in layers.last!.enumerated() {
                for color in ofColor.indices {
                    let gain = node.edge & ofColor[color]
                    guard gain != .zero else { continue }
                    let taken = node.taken | gain
                    guard seen.insert(taken).inserted else { continue }
                    let edge = (node.edge | around(gain)) & ~taken
                    if edge == .zero {
                        var path = [color], index = parent
                        for layer in layers.dropFirst().reversed() {
                            path.append(layer[index].color)
                            index = layer[index].parent
                        }
                        return path.reversed()
                    }
                    var score = 0
                    taken.forEach { score += weight[$0] * 2 }
                    edge.forEach { score += weight[$0] * reach }
                    next.append(Node(taken: taken, edge: edge, score: score, parent: parent, color: color))
                }
            }
            if next.count > width {
                // A ordem em que nasceram desempata: o resultado é sempre o mesmo.
                next = next.enumerated().sorted { ($1.element.score, $0.offset) < ($0.element.score, $1.offset) }.prefix(width).map(\.element)
            }
            layers.append(next)
        }
        return nil
    }
}

extension SIMD4<UInt64> {
    fileprivate mutating func insert(_ index: Int) { self[index >> 6] |= 1 << UInt64(index & 63) }

    fileprivate func forEach(_ body: (Int) -> Void) {
        for word in 0..<4 {
            var bits = self[word]
            while bits != 0 {
                body(word << 6 | bits.trailingZeroBitCount)
                bits &= bits - 1
            }
        }
    }
}
