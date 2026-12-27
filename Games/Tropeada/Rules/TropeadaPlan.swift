/// O caminho que um tropeiro pretende abrir para cumprir as encomendas que faltam.
struct TropeadaPlan: Sendable {
    /// Trilhas que faltam abrir.
    var trails: [Int] = []
    /// Encomendas que o plano cumpre.
    var orders: [Int] = []
    /// Encomendas que ficaram de fora, por falta de caminho ou de mulas.
    var dropped: [Int] = []
    /// Mulas que ainda precisa.
    var length = 0

    private static let farAway: Float = 1000

    /// Um plano barato para estas encomendas, deixando de lado as que não cabem. Com pressa, tenta uma ordem só.
    static func make(_ table: TropeadaTable, seat: Int, orders: [Int], isQuick: Bool = false) -> TropeadaPlan {
        var pending = orders.filter { !table.isDone($0, by: seat) }
        guard !pending.isEmpty else { return TropeadaPlan() }
        let costs = costs(table, seat)
        pending.sort { (TropeadaMap.orders[$0].points, $0) > (TropeadaMap.orders[$1].points, $1) }
        var dropped: [Int] = []
        while !pending.isEmpty {
            var best: (trails: [Int], cost: Float)?, unreachable: Int?
            for sequence in isQuick ? [pending] : sequences(pending) {
                var open = costs, trails: [Int] = [], total: Float = 0
                for order in sequence {
                    guard let path = path(TropeadaMap.orders[order].from, TropeadaMap.orders[order].to, open) else {
                        unreachable = order
                        break
                    }
                    for trail in path where open[trail] > 0 {
                        total += open[trail]
                        open[trail] = 0
                        trails.append(trail)
                    }
                    // Já passou da melhor ordem achada.
                    if let best, total >= best.cost { break }
                }
                if unreachable != nil { break }
                if total < best?.cost ?? .infinity { best = (trails, total) }
            }
            if let lost = unreachable {
                pending.removeAll { $0 == lost }
                dropped.append(lost)
                continue
            }
            let trails = best!.trails, length = trails.reduce(0) { $0 + TropeadaMap.trails[$1].length }
            if length <= table.players[seat].mules {
                return TropeadaPlan(trails: trails, orders: pending, dropped: dropped, length: length)
            }
            dropped.append(pending.removeLast())
        }
        return TropeadaPlan(dropped: dropped)
    }

    /// Custo de cada trilha em cartas, contando a vez gasta para abrir e o que ela rende.
    private static func costs(_ table: TropeadaTable, _ seat: Int) -> [Float] {
        let hand = table.players[seat].hand ?? Load()
        var most = 0
        for cargo in 0..<Load.cargos { most = max(most, hand[cargo]) }
        return TropeadaMap.trails.indices.map { index in
            if table.owners[index] == seat { return 0 }
            guard table.isOpen(index, for: seat) else { return farAway }
            let trail = TropeadaMap.trails[index]
            let held = min(trail.length, trail.cargo.map { hand[$0] } ?? most)
            return Float(trail.length) + 1.2 - 0.25 * Float(TropeadaMap.trailPoints[trail.length]) - 0.25 * Float(held)
        }
    }

    /// As ordens em que vale tentar ligar as encomendas: todas até três, algumas se há mais.
    private static func sequences(_ orders: [Int]) -> [[Int]] {
        switch orders.count {
        case 1: [orders]
        case 2: [orders, [orders[1], orders[0]]]
        case 3:
            [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]].map { $0.map { orders[$0] } }
        default: [orders, orders.reversed(), Array(orders[1...]) + [orders[0]]]
        }
    }

    /// Os vizinhos de cada vila em uma tabela corrida, `width` lugares por vila, com -1 depois do último.
    private static let width = TropeadaMap.trailsByTown.map(\.count).max()! + 1
    private static let links: [(town: Int, trail: Int)] = TropeadaMap.towns.indices.flatMap { town in
        let near = TropeadaMap.trailsByTown[town].map { (town: TropeadaMap.trails[$0].other(town), trail: $0) }
        return near + Array(repeating: (town: -1, trail: -1), count: width - near.count)
    }

    private static func path(_ from: Int, _ to: Int, _ costs: [Float]) -> [Int]? {
        let count = TropeadaMap.towns.count, links = links
        return withUnsafeTemporaryAllocation(of: Float.self, capacity: count) { distance in
            withUnsafeTemporaryAllocation(of: Int.self, capacity: count) { via in
                distance.initialize(repeating: farAway)
                via.initialize(repeating: -1)
                distance[from] = 0
                var done: UInt32 = 0
                while true {
                    var town = -1, least = farAway
                    for index in 0..<count where done & 1 << UInt32(index) == 0 && distance[index] < least {
                        (town, least) = (index, distance[index])
                    }
                    if town < 0 { return nil }
                    if town == to { break }
                    done |= 1 << UInt32(town)
                    for index in town * width..<(town + 1) * width {
                        let next = links[index].town
                        if next < 0 { break }
                        let total = least + costs[links[index].trail]
                        if total < distance[next] {
                            distance[next] = total
                            via[next] = links[index].trail
                        }
                    }
                }
                var path: [Int] = [], town = to
                while town != from {
                    path.append(via[town])
                    town = TropeadaMap.trails[via[town]].other(town)
                }
                return path
            }
        }
    }
}
