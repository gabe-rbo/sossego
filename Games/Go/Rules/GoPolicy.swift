import Darwin
import Foundation

/// Palpite sobre a próxima jogada: um peso para cada característica da casa, somados e comparados entre todas.
///
/// Os pesos foram aprendidos do zero para este projeto, imitando a busca em partidas dela contra ela mesma.
final class GoPolicy: @unchecked Sendable {
    /// Características além da forma 3x3.
    enum Trait {
        static let capture = 0          // 3 tamanhos
        static let rescueCapture = 3    // captura que salva um grupo
        static let escape = 4           // fugir com 1, 2, 3 ou mais liberdades
        static let selfAtari = 7        // grupo pequeno, grupo grande
        static let atari = 9            // 3 tamanhos
        static let squeeze = 12         // deixa um grupo com duas liberdades, 2 tamanhos
        static let strengthen = 14      // 2 tamanhos
        static let nearLast = 16        // 9 distâncias
        static let nearBeforeLast = 25  // 9 distâncias
        static let line = 34            // 5 linhas em 3 fases
        static let koAnswer = 49
        static let count = 50
    }

    static let count = Trait.count + GoShapes.ids.count
    var weights: [Float]
    private let shapes: UnsafeMutablePointer<UInt16>

    static let trained = GoPolicy(base64: GoWeights.base64)
    /// Sem preferência nenhuma.
    static let blank = GoPolicy(weights: Array(repeating: 0, count: count))

    init(weights: [Float]) {
        precondition(weights.count == Self.count, "Pesos do go incompletos")
        self.weights = weights
        shapes = .allocate(capacity: 1 << 16)
        shapes.initialize(from: GoShapes.ids.table, count: 1 << 16)
    }

    deinit { shapes.deallocate() }

    /// Cada peso ocupa dois bytes, em `Float16`.
    convenience init(base64: String) {
        let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) ?? Data()
        self.init(weights: stride(from: 0, to: data.count - 1, by: 2).map {
            Float(Float16(bitPattern: UInt16(data[$0]) | UInt16(data[$0 + 1]) << 8))
        })
    }

    @inline(__always) private static func sizeClass(_ size: Int) -> Int { size == 1 ? 0 : size < 4 ? 1 : 2 }

    @inline(__always) private static func distance(_ a: Int, _ b: Int, _ stride: Int) -> Int {
        let rows = abs(a / stride - b / stride), columns = abs(a % stride - b % stride)
        return rows + columns + max(rows, columns)
    }

    /// Chama `body` com cada característica da jogada em `p`, que precisa ser legal.
    @inline(__always) func forEachTrait(_ sim: GoSim, _ p: Int, phase: Int, _ body: (Int) -> Void) {
        let me = sim.turn, stride = sim.stride
        let code = sim.surroundings(p)
        body(Trait.count + Int(shapes[me == 1 ? code : GoShapes.swapped(code)]))

        var seen = (0, 0, 0, 0), slot = 0
        var threatened = false, captures = false
        for near in FourPoints(p - stride, p - 1, p + 1, p + stride) where sim.isStone(near) {
            let chain = sim.chain(near)
            if chain == seen.0 || chain == seen.1 || chain == seen.2 || chain == seen.3 { continue }
            switch slot {
            case 0: seen.0 = chain
            case 1: seen.1 = chain
            case 2: seen.2 = chain
            default: seen.3 = chain
            }
            slot += 1
            let size = Self.sizeClass(sim.size(chain))
            if sim.color[near] == me {
                if sim.inAtari(chain) { threatened = true
                } else if sim.liberties(chain, limit: 3) == 2 { body(Trait.strengthen + min(size, 1)) }
            } else if sim.inAtari(chain) {
                captures = true
                body(Trait.capture + size)
                if touchesThreatened(sim, chain, me) { body(Trait.rescueCapture) }
            } else {
                switch sim.liberties(chain, limit: 4) {
                case 2: body(Trait.atari + size)
                case 3: body(Trait.squeeze + min(size, 1))
                default: break
                }
            }
        }
        let isSelfAtari = !captures && sim.isSelfAtari(p, me)
        if threatened, !captures {
            body(Trait.escape + (isSelfAtari ? 0 : openAfter(sim, p, me) >= 3 ? 2 : 1))
        } else if isSelfAtari {
            var stones = 0
            sim.forNeighbors(p) { near in if sim.color[near] == me { stones += sim.size(sim.chain(near)) } }
            body(Trait.selfAtari + (stones > 2 ? 1 : 0))
        }
        if sim.last != 0 { body(Trait.nearLast + min(8, Self.distance(p, sim.last, stride) - 2)) }
        if sim.beforeLast != 0 {
            body(Trait.nearBeforeLast + min(8, max(0, Self.distance(p, sim.beforeLast, stride) - 2)))
        }
        let row = p / stride, column = p % stride
        let line = min(min(row, sim.side + 1 - row), min(column, sim.side + 1 - column))
        body(Trait.line + phase * 5 + min(line, 5) - 1)
        if sim.ko != 0, captures { body(Trait.koAnswer) }
    }

    /// O grupo adversário encosta em um grupo meu que está por uma liberdade.
    private func touchesThreatened(_ sim: GoSim, _ chain: Int, _ me: UInt8) -> Bool {
        var found = false
        sim.forStones(chain) { stone in
            guard !found else { return }
            sim.forNeighbors(stone) { near in
                if sim.color[near] == me, sim.inAtari(sim.chain(near)) { found = true }
            }
        }
        return found
    }

    /// Liberdades vazias em volta da casa jogada; aproxima as do grupo que foge por ela.
    private func openAfter(_ sim: GoSim, _ p: Int, _ me: UInt8) -> Int {
        var open = 0
        sim.forNeighbors(p) { near in
            if sim.color[near] == GoSim.empty { open += 1
            } else if sim.color[near] == me, !sim.inAtari(sim.chain(near)) {
                open += sim.liberties(sim.chain(near), limit: 4) - 1
            }
        }
        return open
    }

    /// Começo, meio ou fim, pela parte do tabuleiro já ocupada.
    static func phase(_ sim: GoSim) -> Int {
        let area = sim.side * sim.side, stones = area - sim.emptyCount
        return stones * 8 < area ? 0 : stones * 2 < area ? 1 : 2
    }

    /// As jogadas legais que não fecham um olho próprio, com a chance de cada uma. A soma das chances é 1.
    func candidates(_ sim: GoSim) -> [(move: Int, chance: Float)] {
        var list: [(move: Int, chance: Float)] = []
        list.reserveCapacity(sim.emptyCount)
        let phase = Self.phase(sim), me = sim.turn
        var best = -Float.infinity
        weights.withUnsafeBufferPointer { weights in
            for slot in 0..<sim.emptyCount {
                let p = Int(sim.empties[slot])
                guard sim.isLegal(p, me), !sim.isEye(p, me) else { continue }
                var score: Float = 0
                forEachTrait(sim, p, phase: phase) { score += weights[$0] }
                best = max(best, score)
                list.append((p, score))
            }
        }
        var total: Float = 0
        for index in list.indices {
            list[index].chance = exp(list[index].chance - best)
            total += list[index].chance
        }
        for index in list.indices { list[index].chance /= total }
        return list
    }
}
