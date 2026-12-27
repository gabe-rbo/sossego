import ArcadeKit
import SuiteCore

/// Onde e quando surgem casas e comércios.
enum Growth {
    static let maxShops = 14
    static let maxHomes = 72

    /// Segundos entre dois pedidos em cada comércio, agora.
    static func orderInterval(_ state: VaivemState) -> Double {
        let pace = state.options.pace, age = Double(state.clock) / 60 / pace.doublingTime
        // A procura acelera, para nenhuma partida durar para sempre.
        return pace.orderInterval / (1 + age + age * age * 0.09)
    }

    /// Parte da procura que um comércio já tem. Um comércio novo leva um tempo para ficar conhecido.
    static func fame(_ shop: Shop, _ state: VaivemState) -> Double {
        min(1, 0.2 + Double(state.clock - shop.openedAt) / 60 / 100)
    }

    /// Carros de uma cor para cada um de que ela precisa.
    private static func supply(_ kind: Int, _ state: VaivemState) -> Double {
        // Um carro faz uma viagem em uns 18 segundos. O comércio novo conta pela procura que logo vai ter.
        let demand = state.shops.filter { $0.kind == kind }.reduce(0) { $0 + min(1, fame($1, state) + 0.3) }
        let trips = Double(state.homes.filter { $0.kind == kind }.count * 2) / 18
        return trips * orderInterval(state) / max(demand, 0.01)
    }

    static func tick(_ state: inout VaivemState) {
        let width = viewWidth(state)
        if state.viewWidth < width { state.viewWidth = min(width, state.viewWidth + 0.03) }
        guard state.clock >= state.nextOpening else { return }
        if state.queue.isEmpty { state.queue = plan(&state) }
        guard !state.queue.isEmpty else { return state.nextOpening = state.clock + 600 }
        let opening = state.queue.removeFirst()
        if open(opening, &state) {
            state.revision += 1
            state.tiles += opening.isShop ? 4 : 2
            state.atlas.rebuild(state)
        } else if opening.isShop {
            // Sem lugar para o comércio, as casas dele também não vêm.
            state.queue = []
        }
        // As casas de um comércio novo vêm logo atrás dele, e uma cor com poucos carros não espera a vez.
        let count = Double(state.homes.count + state.shops.count)
        let isUrgent = !state.queue.isEmpty || opening.isShop == false && supply(opening.kind, state) < 1
        let wait = !isUrgent ? state.options.pace.openingInterval * (1 - min(0.45, count * 0.01)) : 3
        state.nextOpening = state.clock + Int(wait * 60)
    }

    private static func viewWidth(_ state: VaivemState) -> Double {
        switch state.homes.count + state.shops.count * 2 {
        case ..<9: 14
        case ..<15: 17
        case ..<23: 20
        case ..<32: 23
        case ..<42: 26
        default: Hex.width
        }
    }

    /// Decide a próxima construção. A frota de cada cor acompanha a procura, para a derrota vir das ruas.
    private static func plan(_ state: inout VaivemState) -> [VaivemState.Opening] {
        let kinds = Set(state.shops.map(\.kind)).count
        let short = (0..<kinds).min { supply($0, state) < supply($1, state) }
        if let short, supply(short, state) < 1.7, state.homes.count < maxHomes { return [.init(kind: short, isShop: false)] }
        // Um comércio só abre se ainda couberem casas para ele, e uma cor nova precisa de muitas.
        if state.shops.count < maxShops, state.homes.count < maxHomes - 14 {
            let isNew = kinds < VaivemState.kinds && state.homes.count < 46 && (kinds < 4 || state.random.chance(2, in: 3))
            let kind = isNew ? kinds : (0..<kinds).max { supply($0, state) < supply($1, state) } ?? 0
            return [.init(kind: kind, isShop: true), .init(kind: kind, isShop: false)]
                + (isNew ? [.init(kind: kind, isShop: false)] : [])
        }
        guard state.homes.count < maxHomes, let short else { return [] }
        return [.init(kind: short, isShop: false)]
    }

    static func open(_ opening: VaivemState.Opening, _ state: inout VaivemState) -> Bool {
        let half = Vector(state.viewWidth, state.viewHeight) * 0.5
        let visible = (0..<Hex.count).filter { cell in
            let gap = Hex.position(cell) - Hex.center
            return abs(gap.x) < half.x - 0.9 && abs(gap.y) < half.y - 0.9
        }
        return opening.isShop ? openShop(opening.kind, visible, &state) : openHome(opening.kind, visible, &state)
    }

    private static func isFree(_ cell: Int?, _ state: VaivemState) -> Bool {
        guard let cell else { return false }
        return state.region.ground[cell] == .land && state.roads[cell] == 0 && !state.isBuilt[cell]
    }

    /// Casas em volta que podem receber rua.
    private static func openSides(_ cell: Int, _ state: VaivemState) -> Int {
        (0..<6).filter { side in
            Hex.neighbor(cell, side).map { !state.isBuilt[$0] && state.region.ground[$0] != .rock } ?? false
        }.count
    }

    private static func touchesBuilding(_ cell: Int, _ state: VaivemState) -> Bool {
        (0..<6).contains { side in Hex.neighbor(cell, side).map { state.isBuilt[$0] } ?? false }
    }

    private static func openShop(_ kind: Int, _ visible: [Int], _ state: inout VaivemState) -> Bool {
        for attempt in 0..<600 {
            let cell = visible[state.random.int(below: visible.count)], way = state.random.int(below: 6)
            guard let left = Hex.neighbor(cell, way), let right = Hex.neighbor(cell, (way + 1) % 6),
                  let gate = Hex.neighbor(cell, (way + 3) % 6) else { continue }
            let cells = [cell, left, right]
            guard (cells + [gate]).allSatisfy({ visible.contains($0) && isFree($0, state) && !touchesBuilding($0, state) }),
                  openSides(gate, state) >= 5 else { continue }
            let spacing = attempt < 300 ? 5.0 : 3.6
            guard state.shops.allSatisfy({ Hex.distance($0.gate, gate) >= spacing }) else { continue }
            for cell in cells { state.isBuilt[cell] = true }
            state.roads[gate] |= 1 << way
            let first = state.clock + 60 * (6 + state.random.int(below: 5))
            state.shops.append(Shop(kind: kind, cells: cells, gate: gate, door: way, openedAt: state.clock, nextOrder: first))
            return true
        }
        return false
    }

    private static func openHome(_ kind: Int, _ visible: [Int], _ state: inout VaivemState) -> Bool {
        let gates = state.shops.filter { $0.kind == kind }.map(\.gate)
        for attempt in 0..<600 {
            let cell = visible[state.random.int(below: visible.count)]
            guard isFree(cell, state), openSides(cell, state) >= 4 else { continue }
            let gap = gates.map { Hex.distance($0, cell) }.min() ?? 0
            // Nem colada ao comércio nem do outro lado do mapa. Uma vizinha da mesma cor forma um bairro.
            guard gap > 2.5, attempt > 400 || gap < 9 else { continue }
            let isCrowded = (0..<6).contains { side in
                guard let next = Hex.neighbor(cell, side) else { return false }
                return state.shop(at: next) != nil || state.isGate(next) || state.home(at: next).map { state.homes[$0].kind != kind } ?? false
            }
            guard !isCrowded else { continue }
            // Uma casa não pode tapar a única saída da vizinha.
            guard (0..<6).allSatisfy({ side in
                guard let next = Hex.neighbor(cell, side), state.home(at: next) != nil else { return true }
                return openSides(next, state) >= 4
            }) else { continue }
            state.isBuilt[cell] = true
            state.homes.append(Home(kind: kind, cell: cell, openedAt: state.clock))
            for _ in 0..<2 { state.cars.append(Car(home: state.homes.count - 1, restsUntil: state.clock + 60)) }
            return true
        }
        return false
    }
}
