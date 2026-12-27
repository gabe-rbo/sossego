import SuiteCore

/// Procura uma ordem de retirada que limpe a mesa, em profundidade e com um limite de posições.
struct MahjongSolver {
    enum Outcome: Equatable {
        /// Pares de índices, na ordem de jogar.
        case solved([Int])
        /// A busca foi até o fim: não há como limpar a mesa.
        case impossible
        /// O limite acabou antes.
        case unknown
    }

    /// As peças que ainda estão na mesa, um bit para cada. A maior disposição tem 144.
    struct Tiles: Hashable {
        private var a: UInt64 = 0
        private var b: UInt64 = 0
        private var c: UInt64 = 0

        func contains(_ index: Int) -> Bool {
            let bit: UInt64 = 1 << (index % 64)
            return (index < 64 ? a : index < 128 ? b : c) & bit != 0
        }

        mutating func toggle(_ index: Int) {
            let bit: UInt64 = 1 << (index % 64)
            if index < 64 { a ^= bit } else if index < 128 { b ^= bit } else { c ^= bit }
        }

        var isEmpty: Bool { a | b | c == 0 }

        func isDisjoint(with other: Tiles) -> Bool { a & other.a | b & other.b | c & other.c == 0 }

        mutating func formUnion(_ other: Tiles) {
            a |= other.a
            b |= other.b
            c |= other.c
        }
    }

    /// Posições por tentativa. Uma busca que se perde em um galho ruim costuma achar a saída rápido com outra
    /// ordem, então vale mais recomeçar muitas vezes que insistir em uma.
    private static let slice = 5_000

    /// O que se sabe de cada posição antes de buscar.
    private let above: [Tiles]
    private let left: [Tiles]
    private let right: [Tiles]
    /// Tudo o que está em cima, direta ou indiretamente.
    private let over: [Tiles]
    private let weights: [Int]
    /// As posições de cada figura que ainda está na mesa, sempre duas ou quatro.
    private let groups: [[Int]]

    private var tiles = Tiles()
    private var path: [Int] = []
    /// Posições que já se sabe que não têm saída.
    private var dead: Set<Tiles> = []
    private var budget = 0
    /// O desempate da ordem das jogadas. Na primeira tentativa não há sorteio.
    private var random: SeededGenerator?

    static func solve(_ state: MahjongRules.State, budget: Int) -> Outcome {
        var solver = MahjongSolver(state)
        var spent = 0
        var attempt = 0
        while spent < budget, !Task.isCancelled {
            let slice = min(MahjongSolver.slice, budget - spent)
            solver.budget = slice
            solver.random = attempt == 0 ? nil : SeededGenerator(seed: UInt64(attempt))
            if solver.search() { return .solved(solver.path) }
            // Sobrou limite: a busca foi até o fim, em qualquer ordem que tenha sido.
            if solver.budget > 0 { return .impossible }
            spent += slice
            attempt += 1
        }
        return .unknown
    }

    private init(_ state: MahjongRules.State) {
        let geometry = state.options.layout.geometry
        func set(_ indices: [Int]) -> Tiles {
            indices.reduce(into: Tiles()) { $0.toggle($1) }
        }
        above = geometry.above.map(set)
        left = geometry.left.map(set)
        right = geometry.right.map(set)

        // De cima para baixo, para quem está em cima já estar pronto.
        var over = above
        for index in geometry.spots.indices.sorted(by: { geometry.spots[$0].z > geometry.spots[$1].z }) {
            for other in geometry.above[index] { over[index].formUnion(over[other]) }
        }
        self.over = over

        /// Quantas peças seguidas há na fileira, para um dos lados.
        func length(_ index: Int, _ side: [[Int]]) -> Int {
            side[index].first.map { 1 + length($0, side) } ?? 0
        }
        // Primeiro as peças altas e as de fileiras compridas, que prendem mais gente.
        weights = geometry.spots.indices.map {
            4 * geometry.spots[$0].z + length($0, geometry.left) + length($0, geometry.right)
        }

        var groups = [[Int]](repeating: [], count: MahjongRules.faceCount)
        for (index, face) in state.faces.enumerated() {
            guard let face else { continue }
            groups[face].append(index)
            tiles.toggle(index)
        }
        self.groups = groups.filter { !$0.isEmpty }
    }

    private func isFree(_ index: Int) -> Bool {
        tiles.isDisjoint(with: above[index]) && (tiles.isDisjoint(with: left[index]) || tiles.isDisjoint(with: right[index]))
    }

    /// Duas peças nunca saem juntas se uma está por cima da outra.
    private func canPair(_ a: Int, _ b: Int) -> Bool {
        !over[a].contains(b) && !over[b].contains(a)
    }

    private mutating func search() -> Bool {
        if tiles.isEmpty { return true }
        if dead.contains(tiles) { return false }
        budget -= 1
        if budget <= 0 || (budget % 1024 == 0 && Task.isCancelled) {
            budget = 0
            return false
        }

        var pairs: [(Int, Int, weight: Int)] = []
        var forced: (Int, Int)?
        var isDead = false
        for group in groups {
            var free = SIMD4<Int>(repeating: 0)
            var present = SIMD4<Int>(repeating: 0)
            var (freeCount, count) = (0, 0)
            for index in group where tiles.contains(index) {
                present[count] = index
                count += 1
                if isFree(index) {
                    free[freeCount] = index
                    freeCount += 1
                }
            }
            guard count > 0 else { continue }
            // Sem como formar os pares que faltam, este caminho já está perdido.
            let canFinish = count == 2
                ? canPair(present[0], present[1])
                : canPair(present[0], present[1]) && canPair(present[2], present[3])
                    || canPair(present[0], present[2]) && canPair(present[1], present[3])
                    || canPair(present[0], present[3]) && canPair(present[1], present[2])
            if !canFinish {
                isDead = true
                break
            }
            // Quando todas as peças de uma figura estão livres, tirá-las nunca atrapalha: não há o que escolher.
            if freeCount == count { forced = (free[0], free[1]) }
            guard forced == nil, freeCount >= 2 else { continue }
            for i in 0..<freeCount {
                for j in (i + 1)..<freeCount {
                    pairs.append((free[i], free[j], weights[free[i]] + weights[free[j]]))
                }
            }
        }

        if !isDead {
            if let forced {
                if step(forced.0, forced.1) { return true }
            } else {
                if random != nil {
                    for i in pairs.indices { pairs[i].weight += random!.int(below: 24) }
                }
                pairs.sort { ($0.weight, $1.0, $1.1) > ($1.weight, $0.0, $0.1) }
                for pair in pairs {
                    if step(pair.0, pair.1) { return true }
                    if budget <= 0 { return false }
                }
            }
        }
        if budget > 0 { dead.insert(tiles) }
        return false
    }

    private mutating func step(_ a: Int, _ b: Int) -> Bool {
        tiles.toggle(a)
        tiles.toggle(b)
        path.append(a)
        path.append(b)
        if search() { return true }
        path.removeLast(2)
        tiles.toggle(a)
        tiles.toggle(b)
        return false
    }
}
