import ArcadeKit
import SuiteCore

public enum VaivemInput: Codable, Equatable, Sendable {
    /// Liga duas casas vizinhas, calçando o que faltar.
    case link(Int, Int)
    /// Desfaz a ligação entre duas casas vizinhas. Uma casa que fica sem nenhuma volta a ser terra.
    case unlink(Int, Int)
    /// Tira a rua de uma casa e devolve os ladrilhos.
    case erase(Int)
    case buyTiles
    /// Usa uma rotatória guardada ou compra outra.
    case addRoundabout(Int)
    case addViaduct(Int, Int)
}

/// Por que uma obra não vale.
public enum BuildProblem: Equatable, Sendable {
    case invalid, rock, building, noTiles, needsCrossing, tooShort, noMoney
}

public enum VaivemRules: RealtimeRules {
    public static let rulesVersion = 1
    public static let defaultOptions = VaivemOptions()
    public static let acceptsInputWhilePaused = true

    public static func status(of state: VaivemState) -> GameStatus {
        state.closedShop == nil ? .playing : .finished(.lost)
    }

    // MARK: Começo

    public static func newGame(options: VaivemOptions, seed: UInt64) throws -> VaivemState {
        var state = VaivemState(options: options, tiles: options.pace.startingTiles, random: SeededGenerator(seed: seed))
        for opening in cluster(0) { _ = Growth.open(opening, &state) }
        state.nextOpening = Int(options.pace.openingInterval * 60 * 1.6)
        state.atlas.rebuild(state)
        return state
    }

    private static func cluster(_ kind: Int) -> [VaivemState.Opening] {
        [.init(kind: kind, isShop: true), .init(kind: kind, isShop: false), .init(kind: kind, isShop: false)]
    }

    // MARK: Ações

    /// `nil` se a obra vale. A tela usa a mesma função para avisar.
    public static func problem(_ input: VaivemInput, in state: VaivemState) -> BuildProblem? {
        func pays(_ item: Purchase, stock: Int = 0) -> BuildProblem? {
            stock > 0 || state.coins >= state.price(of: item) ? nil : .noMoney
        }
        let cells = 0..<Hex.count
        switch input {
        case .link(let a, let b):
            guard cells.contains(a), cells.contains(b), let side = Hex.side(from: a, to: b), !state.isLinked(a, side) else {
                return .invalid
            }
            guard state.region.ground[a] != .rock, state.region.ground[b] != .rock else { return .rock }
            if state.isBuilt[a], state.isBuilt[b] { return .building }
            if state.shop(at: a) != nil || state.shop(at: b) != nil { return .building }
            return cost(a, b, state) > state.tiles ? .noTiles : nil
        case .unlink(let a, let b):
            guard cells.contains(a), cells.contains(b), let side = Hex.side(from: a, to: b), state.isLinked(a, side),
                  state.isLinked(b, Hex.opposite(side)) else { return .invalid }
            return nil
        case .erase(let cell):
            guard cells.contains(cell), state.roads[cell] != 0, state.shop(at: cell) == nil else { return .invalid }
            // A entrada de um comércio não some: só dá para tirar o que se ligou a ela.
            return state.isGate(cell) && state.degree(cell) == 1 ? .invalid : nil
        case .buyTiles: return pays(.tiles)
        case .addRoundabout(let cell):
            guard cells.contains(cell), state.isPaved(cell), !state.roundabouts.contains(cell) else { return .invalid }
            guard state.degree(cell) > 2 else { return .needsCrossing }
            return pays(.roundabout, stock: state.spareRoundabouts)
        case .addViaduct(let a, let b):
            guard cells.contains(a), cells.contains(b), state.isPaved(a), state.isPaved(b),
                  state.viaduct(at: a) == nil, state.viaduct(at: b) == nil else { return .invalid }
            guard Hex.distance(a, b) > 2.5 else { return .tooShort }
            return pays(.viaduct, stock: state.spareViaducts)
        }
    }

    private static func cost(_ a: Int, _ b: Int, _ state: VaivemState) -> Int {
        [a, b].reduce(0) { $0 + (state.isBuilt[$1] || state.roads[$1] != 0 ? 0 : state.paving($1)) }
    }

    public static func apply(_ input: VaivemInput, to state: inout VaivemState) -> Bool {
        guard state.closedShop == nil, problem(input, in: state) == nil else { return false }
        switch input {
        case .link(let a, let b):
            state.tiles -= cost(a, b, state)
            let side = Hex.side(from: a, to: b)!
            // A casa tem uma saída só: a nova toma o lugar da antiga.
            for cell in [a, b] where state.isBuilt[cell] { cut(cell, &state, keeping: cell == a ? b : a) }
            state.roads[a] |= 1 << side
            state.roads[b] |= 1 << Hex.opposite(side)
        case .unlink(let a, let b):
            detach(a, b, &state)
        case .erase(let cell):
            cut(cell, &state, keeping: nil)
        case .buyTiles:
            pay(.tiles, &state)
            state.tiles += VaivemState.pack
            return true
        case .addRoundabout(let cell):
            if state.spareRoundabouts > 0 { state.spareRoundabouts -= 1 } else { pay(.roundabout, &state) }
            state.roundabouts.append(cell)
        case .addViaduct(let a, let b):
            if state.spareViaducts > 0 { state.spareViaducts -= 1 } else { pay(.viaduct, &state) }
            state.viaducts.append(Viaduct(a: a, b: b))
        }
        roadsChanged(&state)
        return true
    }

    private static func pay(_ item: Purchase, _ state: inout VaivemState) {
        state.coins -= state.price(of: item)
        state.bought[item.rawValue] += 1
    }

    private static func roadsChanged(_ state: inout VaivemState) {
        state.revision += 1
        state.atlas.rebuild(state)
        Traffic.reroute(&state)
    }

    /// Solta todas as ligações de uma casa.
    private static func cut(_ cell: Int, _ state: inout VaivemState, keeping kept: Int?) {
        for side in 0..<6 where state.isLinked(cell, side) {
            // A ligação de uma entrada com a porta é fixa.
            guard let next = Hex.neighbor(cell, side), state.isLinked(next, Hex.opposite(side)) else { continue }
            detach(cell, next, &state, keeping: kept)
        }
        guard !state.isBuilt[cell], cell != kept else { return }
        clear(cell, &state)
    }

    private static func detach(_ a: Int, _ b: Int, _ state: inout VaivemState, keeping kept: Int? = nil) {
        let side = Hex.side(from: a, to: b)!
        state.roads[a] &= ~(1 << side)
        state.roads[b] &= ~(1 << Hex.opposite(side))
        for cell in [a, b] where !state.isBuilt[cell] && cell != kept && state.roads[cell] == 0 {
            state.tiles += state.paving(cell)
            clear(cell, &state)
        }
    }

    /// Tira viaduto e rotatória que perderam o apoio.
    private static func clear(_ cell: Int, _ state: inout VaivemState) {
        if let index = state.roundabouts.firstIndex(of: cell) {
            state.roundabouts.remove(at: index)
            state.spareRoundabouts += 1
        }
        if let index = state.viaduct(at: cell) {
            for car in state.cars.indices {
                guard let used = state.cars[car].viaduct else { continue }
                if used == index { Traffic.recall(car, &state) } else if used > index { state.cars[car].viaduct = used - 1 }
            }
            state.viaducts.remove(at: index)
            state.spareViaducts += 1
        }
    }

    // MARK: Passo

    public static func tick(_ state: inout VaivemState) {
        guard state.closedShop == nil else { return }
        if !state.atlas.isReady { state.atlas.rebuild(state) }
        state.clock += 1
        Growth.tick(&state)
        for index in state.shops.indices { receive(index, &state) }
        if state.clock % 6 == 0 { dispatch(&state) }
        Traffic.tick(&state)
        for index in state.shops.indices { crowd(index, &state) }
    }

    private static func receive(_ index: Int, _ state: inout VaivemState) {
        guard state.clock >= state.shops[index].nextOrder else { return }
        let mean = Growth.orderInterval(state) / Growth.fame(state.shops[index], state)
        state.shops[index].nextOrder = state.clock + Int(mean * 60 * Double(500 + state.random.int(below: 1001)) / 1000)
        // No modo sem fim, os pedidos não passam disto.
        guard state.shops[index].orders < 24 else { return }
        state.shops[index].orders += 1
        state.ordered += 1
    }

    /// Manda o carro livre mais próximo da mesma cor para cada pedido sem carro.
    private static func dispatch(_ state: inout VaivemState) {
        for shop in state.shops.indices {
            while state.shops[shop].orders > state.shops[shop].reserved {
                let table = state.atlas.shopTable(shop, state)
                var best: (cost: Float, car: Int)?
                for index in state.cars.indices where state.cars[index].task == .idle && state.cars[index].restsUntil <= state.clock {
                    let home = state.homes[state.cars[index].home]
                    guard home.kind == state.shops[shop].kind, table[home.cell] < Atlas.far else { continue }
                    if best == nil || table[home.cell] < best!.cost { best = (table[home.cell], index) }
                }
                guard let best else { break }
                state.cars[best.car].task = .going(shop: shop)
                state.cars[best.car].waited = 0
                state.shops[shop].reserved += 1
            }
        }
    }

    private static func crowd(_ index: Int, _ state: inout VaivemState) {
        let step = 1 / (state.options.pace.tolerance * 60)
        if state.shops[index].isCrowded {
            state.shops[index].crowding = min(1, state.shops[index].crowding + step)
            if state.shops[index].crowding >= 1, !state.options.isEndless { state.closedShop = index }
        } else if state.shops[index].crowding > 0 {
            state.shops[index].crowding = max(0, state.shops[index].crowding - step * 1.5)
        }
    }
}
