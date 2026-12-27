import ArcadeKit

/// Distância de cada casa a cada construção pelas ruas. Refeito quando as ruas mudam e só para quem precisa.
///
/// Todo carro desce a tabela do seu destino, então ninguém anda em círculos. O trânsito não entra na conta:
/// com ele, os carros mudariam de ideia o tempo todo.
struct Atlas: Sendable {
    static let far: Float = 1e9
    /// Quanto um cruzamento atrasa, em casas.
    private static let crossing: Float = 1.2
    private static let circling: Float = 0.5

    private(set) var isReady = false
    /// Número de ruas em cada casa.
    private(set) var degree: [UInt8] = []
    private(set) var isRoundabout: [Bool] = []
    /// Viaduto em cada casa, ou -1.
    private(set) var viaduct: [Int8] = []
    private var toShop: [[Float]] = []
    private var toHome: [[Float]] = []

    mutating func reset() { isReady = false }

    mutating func rebuild(_ state: VaivemState) {
        viaduct = Array(repeating: -1, count: Hex.count)
        for (index, bridge) in state.viaducts.enumerated() {
            viaduct[bridge.a] = Int8(index)
            viaduct[bridge.b] = Int8(index)
        }
        degree = state.roads.indices.map { UInt8(state.roads[$0].nonzeroBitCount) + (viaduct[$0] < 0 ? 0 : 1) }
        isRoundabout = Array(repeating: false, count: Hex.count)
        for cell in state.roundabouts { isRoundabout[cell] = true }
        toShop = Array(repeating: [], count: state.shops.count)
        toHome = Array(repeating: [], count: state.homes.count)
        isReady = true
    }

    /// Distâncias até a entrada de um comércio.
    mutating func shopTable(_ index: Int, _ state: VaivemState) -> [Float] {
        if toShop[index].isEmpty { toShop[index] = table(from: state.shops[index].gate, state) }
        return toShop[index]
    }

    mutating func homeTable(_ index: Int, _ state: VaivemState) -> [Float] {
        if toHome[index].isEmpty { toHome[index] = table(from: state.homes[index].cell, state) }
        return toHome[index]
    }

    private func toll(_ cell: Int) -> Float {
        1 + (degree[cell] < 3 ? 0 : isRoundabout[cell] ? Self.circling : Self.crossing)
    }

    /// Dijkstra.
    private func table(from goal: Int, _ state: VaivemState) -> [Float] {
        var distance = Array(repeating: Self.far, count: Hex.count)
        var heap = Heap()
        distance[goal] = 0
        heap.push(0, goal)
        while let (cost, cell) = heap.pop() {
            guard cost <= distance[cell] else { continue }
            // Uma construção só serve de começo ou de fim.
            if state.isBuilt[cell], cell != goal { continue }
            func reach(_ next: Int, _ extra: Float) {
                let total = cost + toll(cell) + extra
                if total < distance[next] - 0.001 {
                    distance[next] = total
                    heap.push(total, next)
                }
            }
            for side in 0..<6 where state.isLinked(cell, side) {
                guard let next = Hex.neighbor(cell, side), state.isLinked(next, Hex.opposite(side)) else { continue }
                reach(next, 0)
            }
            if viaduct[cell] >= 0 {
                let bridge = state.viaducts[Int(viaduct[cell])]
                reach(bridge.other(than: cell), Float(bridge.length) * 0.45)
            }
        }
        return distance
    }
}

private struct Heap {
    private var items: [(cost: Float, cell: Int)] = []

    mutating func push(_ cost: Float, _ cell: Int) {
        items.append((cost, cell))
        var child = items.count - 1
        while child > 0, items[child].cost < items[(child - 1) / 2].cost {
            items.swapAt(child, (child - 1) / 2)
            child = (child - 1) / 2
        }
    }

    mutating func pop() -> (Float, Int)? {
        guard let first = items.first else { return nil }
        let last = items.removeLast()
        guard !items.isEmpty else { return first }
        items[0] = last
        var parent = 0
        while true {
            var least = parent
            for child in [parent * 2 + 1, parent * 2 + 2] where child < items.count && items[child].cost < items[least].cost {
                least = child
            }
            if least == parent { return first }
            items.swapAt(parent, least)
            parent = least
        }
    }
}

/// Dá para refazer a partir da posição: não vai para o arquivo nem entra na comparação.
extension Atlas: Codable, Equatable {
    init(from decoder: any Decoder) throws {}
    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(true)
    }
    static func == (a: Self, b: Self) -> Bool { true }
}
