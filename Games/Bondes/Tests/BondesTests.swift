import ArcadeKit
import BondesRules
import SuiteCore
import Testing

/// As pessoas não somem nem se multiplicam, e as contas de bondes, pontes e passagens fecham.
private func checkBooks(_ state: BondesState) {
    let waiting = state.stops.reduce(0) { $0 + $1.waiting.count }
    let riding = state.trams.reduce(0) { $0 + $1.riders.count }
    #expect(state.arrived == waiting + riding + state.delivered)
    #expect(state.trams.count + state.spareTrams == 3 + state.bought[Purchase.tram.rawValue])
    #expect(state.trams.reduce(state.spareTrailers) { $0 + $1.trailers } == state.bought[Purchase.trailer.rawValue])
    #expect(state.lines.count == 3 + state.bought[Purchase.line.rawValue])
    #expect(state.bridges == state.town.bridges + state.bought[Purchase.bridge.rawValue])
    #expect(state.bridgesNeeded() <= state.bridges)
    #expect(state.coins >= 0)
    #expect(state.trams.allSatisfy { $0.riders.count <= $0.capacity && state.lines[$0.line].isDrawn })
    #expect(state.stops.allSatisfy { !$0.waiting.contains($0.place) })
}

/// Riscos ao acaso, inclusive com bondes no meio do caminho.
private func scribble(_ state: BondesState, _ random: inout SeededGenerator) -> BondesInput? {
    guard random.chance(1, in: 40) else { return nil }
    let line = random.int(below: state.lines.count)
    switch random.int(below: 10) {
    case 0...4:
        let stops = Array(random.shuffled(state.stops.indices).prefix(2 + random.int(below: 5)))
        return .setRoute(line: line, stops: stops, isLoop: random.chance(1, in: 3))
    case 5: return .setRoute(line: line, stops: [], isLoop: false)
    case 6: return .addTram(line: line)
    case 7: return random.chance(1, in: 2) ? .addTrailer(line: line) : .removeTram(line: line)
    case 8: return random.chance(1, in: 2) ? .buyBridge : .buyLine
    default: return .buyShelter(stop: random.int(below: state.stops.count))
    }
}

@Test(arguments: Town.all.indices) func randomScribblesKeepTheBooks(town: Int) throws {
    for seed in 0..<4 {
        try checkRealtime(BondesRules.self, options: .init(town: town, pace: .busy, isEndless: true),
                          seed: UInt64(seed), ticks: 60 * 150, input: scribble) { state in
            if state.clock % 50 == 0 { checkBooks(state) }
        }
    }
}

@Test func seedIsStableForever() throws {
    let state = try Bot.play(.init(), seed: 7, limit: 60 * 120)
    #expect(state.stops.map(\.place.rawValue) == [0, 1, 2, 2, 2, 1, 6, 1])
    #expect([state.arrived, state.delivered, state.coins] == [79, 66, 11])
}

@Test func stopsStayOnLandAndApart() throws {
    for town in Town.all.indices {
        let state = try Bot.play(.init(town: town, pace: .frantic, isEndless: true), seed: 3, limit: 60 * 60 * 14)
        #expect(state.stops.count == BondesState.maxStops)
        #expect(Set(state.stops.map(\.place)).count == Place.allCases.count)
        #expect(Place.landmarks.allSatisfy { place in state.stops.filter { $0.place == place }.count == 1 })
        for (index, stop) in state.stops.enumerated() {
            #expect(!state.town.isWater(stop.position))
            #expect(state.stops[..<index].allSatisfy { ($0.position - stop.position).length >= 2 })
        }
    }
}

@Test func doingNothingLosesSoonerInFasterPaces() throws {
    var previous = Int.max
    for pace in Pace.allCases {
        var state = try BondesRules.newGame(options: .init(pace: pace), seed: 5)
        while state.closedStop == nil, state.clock < 60 * 600 { BondesRules.tick(&state) }
        #expect(BondesRules.status(of: state) == .finished(.lost))
        #expect(state.seconds > 45 && state.seconds < previous)
        previous = state.seconds
    }
}

@Test func endlessNeverCloses() throws {
    var state = try BondesRules.newGame(options: .init(isEndless: true), seed: 5)
    for _ in 0..<60 * 400 { BondesRules.tick(&state) }
    #expect(state.stops.contains { $0.crowding == 1 })
    #expect(BondesRules.status(of: state) == .playing)
}

@Test func fasterPacesAreHarderForTheSamePlayer() throws {
    let averages = try Pace.allCases.map { pace in
        try (1...6).reduce(0) { try $0 + Bot.play(.init(town: $1 % 4, pace: pace), seed: UInt64($1)).seconds } / 6
    }
    #expect(averages == averages.sorted(by: >), "\(averages)")
    #expect(averages[3] > 180, "\(averages)")
}

// MARK: Rede

private func start(_ routes: [([Int], Bool)], seed: UInt64 = 7) throws -> BondesState {
    var state = try BondesRules.newGame(options: .init(isEndless: true), seed: seed)
    for (line, route) in routes.enumerated() {
        #expect(BondesRules.apply(.setRoute(line: line, stops: route.0, isLoop: route.1), to: &state))
    }
    return state
}

@Test func peopleChangeLines() throws {
    // Vila e feira em uma linha, feira e escola em outra: da vila à escola só com baldeação.
    var state = try start([([0, 1], false), ([1, 2], false)])
    var sawTransfer = false
    for _ in 0..<60 * 40 {
        BondesRules.tick(&state)
        if state.trams[1].riders.contains(.home) || state.trams[0].riders.contains(.school) { sawTransfer = true }
        checkBooks(state)
    }
    #expect(sawTransfer)
    #expect(state.delivered >= state.arrived / 2)
}

@Test func nobodyBoardsTowardsAnUnreachablePlace() throws {
    var state = try start([([0, 1], false)])
    for _ in 0..<60 * 60 {
        BondesRules.tick(&state)
        #expect(state.trams.allSatisfy { !$0.riders.contains(.school) })
    }
    #expect(state.stops[0].waiting.contains(.school))
}

@Test func routeRules() throws {
    let state = try start([([0, 1], false)])
    func problem(_ stops: [Int], _ isLoop: Bool = false) -> RouteProblem? {
        BondesRules.problem(line: 1, stops: stops, isLoop: isLoop, in: state)
    }
    #expect(problem([0]) == .invalid)
    #expect(problem([0, 0]) == .invalid)
    #expect(problem([0, 1, 0]) == .invalid)
    #expect(problem([0, 1], true) == .invalid)
    #expect(problem([0, 9]) == .invalid)
    #expect(problem([0, 1, 2], true) == nil)
    #expect(BondesRules.problem(line: 5, stops: [0, 1], isLoop: false, in: state) == .invalid)
}

@Test func linesShareABridgeAndItRunsOut() throws {
    let options = BondesOptions(town: 3, isEndless: true)
    var state = try Bot.play(options, seed: 2, limit: 60 * 200)
    for line in state.lines.indices { _ = BondesRules.apply(.setRoute(line: line, stops: [], isLoop: false), to: &state) }
    #expect(state.bridgesNeeded() == 0)
    let pairs = state.stops.indices.flatMap { a in state.stops.indices.filter { $0 > a }.map { (a, $0) } }
    let (a, b) = try #require(pairs.first { state.track($0.0, $0.1).crossings == 1 })
    #expect(BondesRules.apply(.setRoute(line: 0, stops: [a, b], isLoop: false), to: &state))
    #expect(BondesRules.apply(.setRoute(line: 1, stops: [b, a], isLoop: false), to: &state))
    #expect(state.bridgesNeeded() == 1)
    // Ziguezague de uma ilha para outra.
    let west = state.stops.indices.filter { state.stops[$0].position.x < 9 }
    let east = state.stops.indices.filter { state.stops[$0].position.x > 18 }
    let zigzag = zip(west, east).flatMap { [$0, $1] }
    #expect(zigzag.count >= 4)
    let problem = BondesRules.problem(line: 2, stops: zigzag, isLoop: false, in: state)
    #expect(problem != nil && problem != .invalid)
}

@Test func shopChargesMoreEachTime() throws {
    var state = try start([([0, 1, 2], true)])
    let price = state.price(of: .bridge)
    while state.coins < price { BondesRules.tick(&state) }
    let coins = state.coins
    #expect(BondesRules.apply(.buyBridge, to: &state))
    #expect(state.coins == coins - price && state.price(of: .bridge) > price)
    let before = state
    #expect(!BondesRules.apply(.buyLine, to: &state))
    #expect(state == before)
}

@Test func garageTramsComeBackForFree() throws {
    var state = try start([([0, 1], false), ([1, 2], false)])
    #expect(state.spareTrams == 1 && state.trams.count == 2)
    #expect(BondesRules.apply(.addTram(line: 0), to: &state))
    #expect(BondesRules.apply(.setRoute(line: 0, stops: [], isLoop: false), to: &state))
    #expect(state.spareTrams == 2 && state.trams.count == 1)
    checkBooks(state)
}

@Test func aTramFinishesItsWayWhenTheLineMoves() throws {
    var state = try start([([0, 1], false)])
    while state.trams[0].isStopped || state.trams[0].travelled < 0.5 { BondesRules.tick(&state) }
    func place(_ state: BondesState) -> Vector {
        let tram = state.trams[0]
        return state.position(from: tram.from, to: tram.to, at: tram.travelled).place
    }
    let before = place(state), target = state.trams[0].to
    let other = target == 0 ? 1 : 0
    #expect(BondesRules.apply(.setRoute(line: 0, stops: [other, 2], isLoop: false), to: &state))
    #expect((place(state) - before).length < 1e-9)
    while !state.trams[0].isStopped { BondesRules.tick(&state) }
    #expect(state.trams[0].to == target)
    for _ in 0..<60 * 20 { BondesRules.tick(&state) }
    #expect([other, 2].contains(state.trams[0].to))
}

@Test func strandedPeopleGetOff() throws {
    var state = try start([([0, 1, 2], false)])
    while !state.trams[0].riders.contains(.school) || state.trams[0].isStopped { BondesRules.tick(&state) }
    #expect(BondesRules.apply(.setRoute(line: 0, stops: [0, 1], isLoop: false), to: &state))
    for _ in 0..<60 * 10 { BondesRules.tick(&state) }
    #expect(!state.trams[0].riders.contains(.school))
    checkBooks(state)
}

@Test func tramsOfALineKeepTheirDistance() throws {
    var state = try BondesRules.newGame(options: .init(isEndless: true), seed: 4)
    #expect(BondesRules.apply(.setRoute(line: 0, stops: [0, 1, 2], isLoop: true), to: &state))
    for _ in 0..<2 { #expect(BondesRules.apply(.addTram(line: 0), to: &state)) }
    var together = 0, laps = 0
    for _ in 0..<60 * 120 {
        BondesRules.tick(&state)
        laps += state.trams.count { $0.isStopped }
        for (index, tram) in state.trams.enumerated() {
            for other in state.trams[..<index] where tram.fading == 0 && other.fading == 0 && tram.from == other.from && tram.to == other.to {
                if abs(tram.travelled - other.travelled) < Tram.coupling * 0.95 { together += 1 }
            }
        }
    }
    #expect(together == 0)
    // Ninguém fica preso atrás do outro para sempre.
    #expect(laps > 1000)
}
