import ArcadeKit
import SuiteCore
import VaivemRules

/// Um jogador simples: liga cada casa aos comércios da sua cor pelo caminho mais barato e gasta as entregas em
/// ladrilhos, rotatórias e viadutos.
struct Bot {
    /// Passos entre duas decisões.
    var patience = 90
    /// Quanto ele foge de criar cruzamentos, em ladrilhos.
    var junctionFear = 2.0
    /// Se compra rotatórias e viadutos.
    var spends = true

    static func play(_ options: VaivemOptions, seed: UInt64, bot: Bot = Bot(), limit: Int = 60 * 60 * 40) throws -> VaivemState {
        var state = try VaivemRules.newGame(options: options, seed: seed)
        while state.closedShop == nil, state.clock < limit {
            if state.clock % bot.patience == 0 { for input in bot.inputs(state) { _ = VaivemRules.apply(input, to: &state) } }
            VaivemRules.tick(&state)
        }
        return state
    }

    func inputs(_ state: VaivemState) -> [VaivemInput] {
        for home in state.homes.sorted(by: { $0.openedAt < $1.openedAt }) {
            let reached = Self.network(from: home.cell, state)
            for shop in state.shops where shop.kind == home.kind && !reached.contains(shop.gate) {
                guard let path = path(from: home.cell, to: shop.gate, state) else { continue }
                let links = zip(path, path.dropFirst()).filter { a, b in !state.isLinked(a, Hex.side(from: a, to: b)!) }
                let price = Set(links.flatMap { [$0.0, $0.1] }).filter { !state.isBuilt[$0] && state.roads[$0] == 0 }
                    .reduce(0) { $0 + state.paving($1) }
                if price > state.tiles { return state.coins >= state.price(of: .tiles) ? [.buyTiles] : [] }
                return links.map { .link($0.0, $0.1) }
            }
        }
        return spends ? spend(state) : []
    }

    /// Todas as casas alcançáveis pelas ruas.
    static func network(from start: Int, _ state: VaivemState) -> Set<Int> {
        var seen: Set = [start], stack = [start]
        while let cell = stack.popLast() {
            if state.isBuilt[cell], cell != start { continue }
            for side in 0..<6 where state.isLinked(cell, side) {
                if let next = Hex.neighbor(cell, side), seen.insert(next).inserted { stack.append(next) }
            }
            if let bridge = state.viaduct(at: cell) {
                let next = state.viaducts[bridge].other(than: cell)
                if seen.insert(next).inserted { stack.append(next) }
            }
        }
        return seen
    }

    func path(from start: Int, to goal: Int, _ state: VaivemState) -> [Int]? {
        var cost = [start: 0.0], came: [Int: Int] = [:], open: Set = [start]
        while let cell = open.min(by: { (cost[$0]!, $0) < (cost[$1]!, $1) }) {
            open.remove(cell)
            if cell == goal {
                var path = [goal]
                while let last = came[path[0]] { path.insert(last, at: 0) }
                return path
            }
            // Uma casa já ligada segue pela rua que tem.
            let isTied = cell == start && state.roads[start] != 0
            for side in 0..<6 {
                guard let next = Hex.neighbor(cell, side), !state.isBuilt[next], state.region.ground[next] != .rock else { continue }
                let isLinked = state.isLinked(cell, side)
                if isTied, !isLinked { continue }
                var step = 0.45
                if !isLinked {
                    step = state.roads[next] != 0 ? 0.6 + junctionFear : Double(state.paving(next))
                    if cell != start, state.roads[cell] != 0 { step += junctionFear }
                }
                let total = cost[cell]! + step
                if total < cost[next] ?? .infinity {
                    cost[next] = total
                    came[next] = cell
                    open.insert(next)
                }
            }
        }
        return nil
    }

    private func spend(_ state: VaivemState) -> [VaivemInput] {
        if state.tiles < 14 { return state.coins >= state.price(of: .tiles) ? [.buyTiles] : [] }
        // Uma rotatória onde mais carros esperam, ou um viaduto entre a casa mais distante e o comércio mais cheio.
        var jam: [Int: Int] = [:]
        for car in state.cars { if let cell = car.cell, car.viaduct == nil { jam[cell, default: 0] += 1 } }
        let crossings = jam.keys.filter { state.degree($0) > 2 && !state.roundabouts.contains($0) }.sorted()
        func heat(_ cell: Int) -> Int {
            jam[cell, default: 0] + (0..<6).reduce(0) { $0 + (state.isLinked(cell, $1) ? jam[Hex.neighbor(cell, $1)!, default: 0] : 0) }
        }
        if let worst = crossings.max(by: { heat($0) < heat($1) }), heat(worst) > 3,
           VaivemRules.problem(.addRoundabout(worst), in: state) == nil { return [.addRoundabout(worst)] }
        if let shop = state.shops.max(by: { $0.orders < $1.orders }), shop.orders > 4, state.viaduct(at: shop.gate) == nil {
            let far = state.homes.filter { $0.kind == shop.kind }.compactMap { home in
                (0..<6).first { state.isLinked(home.cell, $0) }.flatMap { Hex.neighbor(home.cell, $0) }
            }.filter { state.viaduct(at: $0) == nil && !state.isGate($0) }
                .max { Hex.distance($0, shop.gate) < Hex.distance($1, shop.gate) }
            if let far, VaivemRules.problem(.addViaduct(far, shop.gate), in: state) == nil { return [.addViaduct(far, shop.gate)] }
        }
        return []
    }
}
