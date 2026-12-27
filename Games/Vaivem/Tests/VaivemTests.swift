import ArcadeKit
import SuiteCore
import Testing
import VaivemRules

/// Os pedidos, os carros e os ladrilhos não somem nem se multiplicam.
private func checkBooks(_ state: VaivemState) {
    let waiting = state.shops.reduce(0) { $0 + $1.orders }
    #expect(state.ordered == waiting + state.delivered)
    #expect(state.cars.count == state.homes.count * 2)
    for (index, shop) in state.shops.enumerated() {
        let coming = state.cars.filter { car in
            switch car.task {
            case .going(let goal), .visiting(let goal, _): goal == index
            default: false
            }
        }.count
        #expect(coming == shop.reserved && shop.reserved <= shop.orders)
    }
    let paved = (0..<Hex.count).filter { state.isPaved($0) }
    let used = paved.filter { !state.isGate($0) }.reduce(0) { $0 + state.paving($1) }
    let start = newGameTiles(state.options), gifts = (state.homes.count - 2) * 2 + (state.shops.count - 1) * 4
    #expect(state.tiles + used == start + gifts + state.bought[Purchase.tiles.rawValue] * VaivemState.pack)
    #expect(state.roundabouts.count + state.spareRoundabouts == state.bought[Purchase.roundabout.rawValue])
    #expect(state.viaducts.count + state.spareViaducts == state.bought[Purchase.viaduct.rawValue])
    #expect(state.homes.allSatisfy { state.roads[$0.cell].nonzeroBitCount <= 1 })
    #expect(state.cars.allSatisfy { car in car.cell.map { state.isPaved($0) } ?? true })
    #expect(state.viaducts.allSatisfy { state.isPaved($0.a) && state.isPaved($0.b) })
    // Ruas têm mão dupla, a não ser na porta do comércio.
    for cell in paved {
        for side in 0..<6 where state.isLinked(cell, side) {
            let next = Hex.neighbor(cell, side)!
            #expect(state.isLinked(next, Hex.opposite(side)) || state.shop(at: next) != nil)
        }
    }
}

private func newGameTiles(_ options: VaivemOptions) -> Int { (try? VaivemRules.newGame(options: options, seed: 1).tiles) ?? -1 }

/// Obras ao acaso no meio do trânsito, sobre uma rede que liga as casas de verdade.
private func scribble(_ state: VaivemState, _ random: inout SeededGenerator) -> VaivemInput? {
    if state.clock % 6 == 0, let input = Bot(junctionFear: 0.5).inputs(state).first { return input }
    guard random.chance(1, in: 50) else { return nil }
    let paved = (0..<Hex.count).filter { state.isPaved($0) }
    guard let cell = random.element(of: paved), let other = random.element(of: paved) else { return nil }
    let next = Hex.neighbor(cell, random.int(below: 6)) ?? cell
    switch random.int(below: 8) {
    case 0: return .erase(cell)
    case 1: return .unlink(cell, next)
    case 2...4: return .link(cell, next)
    case 5: return .addRoundabout(cell)
    case 6: return .addViaduct(cell, other)
    default: return .buyTiles
    }
}

@Test(arguments: Region.all.indices) func roadWorksKeepTheBooks(region: Int) throws {
    for seed in 0..<2 {
        try checkRealtime(VaivemRules.self, options: .init(region: region, pace: .frantic, isEndless: true),
                          seed: UInt64(seed), ticks: 60 * 200, input: scribble) { state in
            if state.clock % 60 == 0 { checkBooks(state) }
        }
    }
}

/// O trânsito engarrafa, mas não trava: mesmo com pedidos sem fim, ninguém espera mais de meio minuto.
@Test(arguments: [0.0, 2]) func trafficNeverLocks(junctionFear: Double) throws {
    var state = try VaivemRules.newGame(options: .init(region: 1, pace: .frantic, isEndless: true), seed: 8)
    let bot = Bot(junctionFear: junctionFear, spends: false)
    var longest = 0
    for _ in 0..<60 * 60 * 12 {
        if state.clock % 60 == 0 { for input in bot.inputs(state) { _ = VaivemRules.apply(input, to: &state) } }
        VaivemRules.tick(&state)
        longest = max(longest, state.cars.reduce(0) { max($0, $1.cell == nil ? 0 : $1.waited) })
    }
    #expect(state.shops.contains { $0.orders > 12 })
    #expect(longest < 60 * 30)
    checkBooks(state)
}

@Test func carsKeepTheirDistance() throws {
    var state = try Bot.play(.init(region: 2, pace: .frantic, isEndless: true), seed: 5, bot: Bot(junctionFear: 0), limit: 60 * 60 * 8)
    for _ in 0..<600 {
        VaivemRules.tick(&state)
        let lanes = Dictionary(grouping: state.cars.filter { $0.cell != nil && $0.viaduct == nil }) { $0.cell! * 8 + $0.entry }
        for lane in lanes.values {
            let places = lane.map(\.travelled).sorted()
            #expect(zip(places, places.dropFirst()).allSatisfy { $1 - $0 > Car.length * 0.7 })
        }
    }
}

@Test func seedIsStableForever() throws {
    let state = try Bot.play(.init(), seed: 7, limit: 60 * 180)
    #expect(state.shops.map(\.gate) == [152, 243, 290, 386, 285])
    #expect([state.homes.count, state.ordered, state.delivered, state.coins, state.tiles] == [17, 82, 79, 79, 20])
}

@Test func doingNothingLosesSoonerInFasterPaces() throws {
    var previous = Int.max
    for pace in Pace.allCases {
        var state = try VaivemRules.newGame(options: .init(pace: pace), seed: 5)
        while state.closedShop == nil, state.clock < 60 * 600 { VaivemRules.tick(&state) }
        #expect(VaivemRules.status(of: state) == .finished(.lost))
        #expect(state.seconds > 60 && state.seconds < previous)
        previous = state.seconds
    }
}

@Test func buildingsStayOnLandAndReachable() throws {
    for region in Region.all.indices {
        let state = try Bot.play(.init(region: region, pace: .frantic, isEndless: true), seed: 3, limit: 60 * 60 * 10)
        #expect(Set(state.shops.map(\.kind)).count >= 4 && state.homes.count > 30)
        let built = state.homes.map(\.cell) + state.shops.flatMap(\.cells)
        #expect(Set(built).count == built.count)
        #expect(built.allSatisfy { state.region.ground[$0] == .land && state.isBuilt[$0] })
        for home in state.homes {
            for shop in state.shops where shop.kind == home.kind {
                #expect(Bot.network(from: home.cell, state).contains(shop.gate) || Bot().path(from: home.cell, to: shop.gate, state) != nil)
            }
        }
    }
}

// MARK: Ruas

/// Uma partida nova com a primeira casa ligada ao comércio.
private func start(seed: UInt64 = 7) throws -> (state: VaivemState, path: [Int]) {
    var state = try VaivemRules.newGame(options: .init(isEndless: true), seed: seed)
    let path = try #require(Bot().path(from: state.homes[0].cell, to: state.shops[0].gate, state))
    for (a, b) in zip(path, path.dropFirst()) { #expect(VaivemRules.apply(.link(a, b), to: &state)) }
    return (state, path)
}

@Test func aRoadBringsTheCars() throws {
    var (state, _) = try start()
    for _ in 0..<60 * 60 { VaivemRules.tick(&state) }
    #expect(state.delivered >= 2 && state.coins == state.delivered)
    checkBooks(state)
}

@Test func erasingReturnsTilesAndSendsCarsHome() throws {
    var (state, path) = try start()
    let before = state.tiles
    while !state.cars.contains(where: { $0.cell != nil }) { VaivemRules.tick(&state) }
    let gifts = state.tiles - before
    for cell in path.dropFirst().dropLast() { #expect(VaivemRules.apply(.erase(cell), to: &state)) }
    #expect(state.cars.allSatisfy { $0.cell == nil } && state.shops[0].reserved == 0)
    #expect(state.tiles == before + gifts + path.count - 2)
    let gate = state.shops[0].gate
    #expect(state.isPaved(gate))
    #expect(VaivemRules.problem(.erase(gate), in: state) == .invalid)
    checkBooks(state)
}

@Test func aHomeHasASingleExit() throws {
    var (state, path) = try start()
    let home = path[0]
    let other = try #require((0..<6).compactMap { Hex.neighbor(home, $0) }.first {
        $0 != path[1] && !state.isBuilt[$0] && state.roads[$0] == 0 && state.region.ground[$0] == .land
    })
    #expect(VaivemRules.apply(.link(home, other), to: &state))
    #expect(state.isLinked(home, Hex.side(from: home, to: other)!) && state.roads[home].nonzeroBitCount == 1)
    checkBooks(state)
}

@Test func impossibleWorksAreRefused() throws {
    let (state, path) = try start()
    let gate = state.shops[0].gate, rock = try #require((0..<Hex.count).first { Region.all[1].ground[$0] == .rock })
    #expect(VaivemRules.problem(.link(path[1], path[1]), in: state) == .invalid)
    #expect(VaivemRules.problem(.link(path[0], path[1]), in: state) == .invalid)
    #expect(VaivemRules.problem(.erase(state.shops[0].cells[0]), in: state) == .invalid)
    #expect(VaivemRules.problem(.addRoundabout(path[1]), in: state) == .needsCrossing)
    #expect(VaivemRules.problem(.addViaduct(path[1], path[2]), in: state) == .tooShort)
    #expect(VaivemRules.problem(.buyTiles, in: state) == .noMoney)
    #expect(VaivemRules.problem(.unlink(gate, state.shops[0].cells[0]), in: state) == .invalid)
    #expect(VaivemRules.problem(.link(-1, Hex.count), in: state) == .invalid)
    let hills = try VaivemRules.newGame(options: .init(region: 1), seed: 1)
    let beside = try #require((0..<6).compactMap { Hex.neighbor(rock, $0) }.first)
    #expect(VaivemRules.problem(.link(rock, beside), in: hills) == .rock)
}

/// O coração do jogo: fugir de cruzamentos e gastar bem rende muito mais do que emendar tudo em qualquer lugar.
@Test func goodRoadsBeatCarelessOnes() throws {
    var careful = 0, careless = 0
    for seed in 1...3 {
        careful += try Bot.play(.init(region: seed % 4, pace: .busy), seed: UInt64(seed), bot: Bot(junctionFear: 2)).delivered
        careless += try Bot.play(.init(region: seed % 4, pace: .busy), seed: UInt64(seed), bot: Bot(junctionFear: 0, spends: false)).delivered
    }
    #expect(careful > careless * 3 / 2)
}
