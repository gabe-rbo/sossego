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
    }

    private let geometry: MahjongGeometry
    private let faces: [Int]
    private var tiles = Tiles()
    private var path: [Int] = []
    /// Posições que já se sabe que não têm saída.
    private var dead: Set<Tiles> = []
    private var budget: Int

    static func solve(_ state: MahjongRules.State, budget: Int) -> Outcome {
        var solver = MahjongSolver(state, budget: budget)
        if solver.search() { return .solved(solver.path) }
        return solver.budget > 0 && !Task.isCancelled ? .impossible : .unknown
    }

    private init(_ state: MahjongRules.State, budget: Int) {
        geometry = state.options.layout.geometry
        faces = state.faces.map { $0 ?? -1 }
        self.budget = budget
        for index in faces.indices where faces[index] >= 0 { tiles.toggle(index) }
    }

    private mutating func search() -> Bool {
        if tiles.isEmpty { return true }
        if dead.contains(tiles) { return false }
        budget -= 1
        if budget <= 0 || (budget % 1024 == 0 && Task.isCancelled) {
            budget = 0
            return false
        }

        var free: [[Int]] = Array(repeating: [], count: MahjongRules.faceCount)
        var left = [Int](repeating: 0, count: MahjongRules.faceCount)
        for index in faces.indices where tiles.contains(index) {
            left[faces[index]] += 1
            if geometry.isFree(index, present: tiles.contains) { free[faces[index]].append(index) }
        }

        // Quando todas as peças de uma figura estão livres, tirá-las nunca atrapalha: não há o que escolher.
        if let face = free.indices.first(where: { free[$0].count == left[$0] && left[$0] > 0 }) {
            if step(free[face][0], free[face][1]) { return true }
        } else {
            var pairs: [(Int, Int, weight: Int)] = []
            for group in free where group.count >= 2 {
                for i in group.indices {
                    for j in (i + 1)..<group.count {
                        // Primeiro as peças altas e as que prendem mais vizinhas.
                        let (p, q) = (group[i], group[j])
                        pairs.append((p, q, weight(p) + weight(q)))
                    }
                }
            }
            for pair in pairs.sorted(by: { ($0.weight, $1.0, $1.1) > ($1.weight, $0.0, $0.1) }) {
                if step(pair.0, pair.1) { return true }
                if budget <= 0 { return false }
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

    private func weight(_ index: Int) -> Int {
        4 * geometry.spots[index].z + geometry.left[index].count + geometry.right[index].count
    }
}
