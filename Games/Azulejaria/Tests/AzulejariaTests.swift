import ArcadeKit
import AzulejariaRules
import Foundation
import SuiteCore
import Testing

private func free(_ seed: UInt64 = 5) throws -> AzulejariaState {
    try AzulejariaRules.newGame(options: .init(isFree: true), seed: seed)
}

private func build(_ placements: [Placement], in state: inout AzulejariaState) {
    #expect(AzulejariaRules.apply(.edit(placements), to: &state))
}

private func run(_ state: inout AzulejariaState, seconds: Int) {
    for _ in 0..<seconds * 60 { AzulejariaRules.tick(&state) }
}

/// O barro e os pigmentos que saíram das jazidas estão na planta, foram entregues, usados ou quebrados.
private func checkLedger(_ state: AzulejariaState) {
    let floor = state.onFloor, ledger = state.ledger
    #expect(ledger.clayMade == ledger.clayDelivered + ledger.clayBroken + floor.clay)
    #expect(ledger.potsMade == ledger.potsUsed + ledger.potsBroken + floor.pots)
}

/// A primeira casa de uma jazida, com o que vem à direita livre.
private func bench(_ state: AzulejariaState, _ code: UInt8) throws -> Int {
    try #require(state.ground.indices.first { state.ground[$0] == code })
}

/// O miolo de uma jazida: as nove casas em volta são dela.
private func middle(_ state: AzulejariaState, _ code: UInt8) throws -> Int {
    try #require(state.ground.indices.first { cell in
        let (x, y) = Plan.position(cell)
        return (-1...1).allSatisfy { dx in (-1...1).allSatisfy { dy in Plan.cell(x + dx, y + dy).map { state.ground[$0] } == code } }
    })
}

/// O caminho mais curto entre duas casas: a primeira recebe `machine`, as outras são esteiras. `end` fica de fora.
private func road(_ machine: Machine, from start: Int, to end: Int, in state: AzulejariaState, avoiding: Set<Int> = []) -> [Placement]? {
    var next = Array(repeating: -1, count: Plan.count), queue = [end], head = 0
    next[end] = end
    while head < queue.count, next[start] < 0 {
        let cell = queue[head]
        head += 1
        for side in 0..<4 {
            guard let other = Plan.neighbor(cell, side), next[other] < 0, !avoiding.contains(other),
                  state.machines[other] == .empty else { continue }
            next[other] = cell
            queue.append(other)
        }
    }
    guard next[start] >= 0 else { return nil }
    var steps: [Placement] = [], at = start
    while at != end {
        let side = (0..<4).first { Plan.neighbor(at, $0) == next[at] }!
        steps.append(Placement(at, steps.isEmpty ? machine : .belt, facing: side))
        at = next[at]
    }
    return steps
}

/// Uma olaria ligada ao depósito.
private func delivery(of code: UInt8, in state: AzulejariaState) throws -> [Placement] {
    let start = try middle(state, code)
    let doors = state.machines.indices.filter { state.machines[$0] == .depot }
    return try #require(doors.compactMap { road(.pottery, from: start, to: $0, in: state) }.min { $0.count < $1.count })
}

// MARK: Azulejos

@Test func tilesAreWrittenAndReadTheSame() {
    for text in ["P0P0P0P0", "P1A0--E7", "A1Q3A1Q3/E6--E6--"] { #expect(Tile(stringLiteral: text).description == text) }
}

@Test func machinesWorkOnTiles() {
    let tile: Tile = "P1A2Q3E4"
    #expect(tile.halves.east == "P1A2----")
    #expect(tile.halves.west == "----Q3E4")
    #expect(tile.halves.east.joined(with: tile.halves.west) == tile)
    #expect(tile.turned == "E4P1A2Q3")
    #expect(tile.turned.turned.turned.turned == tile)
    #expect(tile.glazed(5) == "P5A5Q5E5")
    // Sem espaço ao lado, sobe uma camada; uma terceira não cabe.
    let stacked = Tile("P0P0P0P0").joined(with: "E1--E1--")
    #expect(stacked == "P0P0P0P0/E1--E1--")
    #expect(stacked?.joined(with: "--A0--A0") == "P0P0P0P0/E1A0E1A0")
    #expect(stacked?.joined(with: "A0A0A0A0") == nil)
    // Só a camada de cima recebe esmalte, e o que perde o apoio desce.
    #expect(stacked?.glazed(2) == "P0P0P0P0/E2--E2--")
    #expect(Tile("P0P0----/--E1E1--").halves.west == "----E1--")
}

@Test func everyOrderCanBeMadeWithTheToolsAtHand() {
    var tools = Set(Order.starters)
    for order in Order.campaign {
        #expect(Order.isPossible(order.tile), "\(order.title)")
        #expect(Order.tools(for: order.tile).isSubset(of: tools), "\(order.title)")
        tools.formUnion(order.unlocks)
    }
    #expect(tools == Set(Machine.allCases).subtracting([.empty, .depot]))
}

/// Monta uma camada só com o que as máquinas fazem: corta, gira, corta de novo, esmalta e junta.
private func assemble(_ quarters: [Tile.Quarter?]) -> Tile? {
    var result: Tile?
    for (index, quarter) in quarters.enumerated() {
        guard let quarter else { continue }
        // Metade leste, girada, cortada: sobra só o quarto sudeste.
        var piece = Tile.raw(quarter.motif).halves.east.turned.halves.east
        if quarter.glaze != 0 { piece = piece.glazed(quarter.glaze) }
        for _ in 0..<(index + 3) % 4 { piece = piece.turned }
        result = result.map { $0.joined(with: piece) } ?? piece
    }
    return result
}

@Test func machinesReallyMakeEveryOrder() throws {
    var random = SeededGenerator(seed: 3)
    let tiles = Order.campaign.map(\.tile) + (0..<600).map { Order.randomTile(difficulty: $0 / 20, &random) }
    for tile in tiles {
        let layers = (0..<tile.layerCount).map { layer in (0..<4).map { tile.quarter($0, layer: layer) } }
        let base = try #require(assemble(layers[0]), "\(tile)")
        let made = try layers.count == 1 ? base : base.joined(with: #require(assemble(layers[1])))
        #expect(made == tile, "\(tile)")
    }
}

// MARK: Transporte

@Test func aFullBeltCarriesOneTilePerBeat() throws {
    var state = try free()
    let cell = try middle(state, 1), width = Plan.width
    // Seis olarias dão mais do que a esteira leva.
    let potteries = (-1...1).flatMap { [Placement(cell + $0 - width, .pottery, facing: 1), Placement(cell + $0 + width, .pottery, facing: 3)] }
    build(potteries + (-1...1).map { Placement(cell + $0, .belt) } + [Placement(cell + 2, .rubble)], in: &state)
    run(&state, seconds: 10)
    let before = state.ledger.clayBroken
    run(&state, seconds: 60)
    #expect(abs((state.ledger.clayBroken - before) / 4 - 3600 / state.beat) <= 1)
    checkLedger(state)
}

@Test func mergesTakeTurns() throws {
    var state = try free()
    let cell = try middle(state, 1), width = Plan.width
    // Duas olarias numa esteira que uma serra lenta esvazia: há fila, e cada lado cede metade.
    build([
        Placement(cell - 1 - width, .pottery, facing: 1), Placement(cell - 1 + width, .pottery, facing: 3),
        Placement(cell - 1, .belt), Placement(cell, .saw), Placement(cell - width, .rubble), Placement(cell + width, .rubble),
    ], in: &state)
    run(&state, seconds: 10)
    var entries = [0, 0, 0, 0]
    for _ in 0..<3600 {
        AzulejariaRules.tick(&state)
        if state.clock == state.beatAt, !state.item(cell - 1, 0).isNone, state.didMove(cell - 1, 0) { entries[state.entry(cell - 1, 0)] += 1 }
    }
    #expect(entries[1] > 30)
    #expect(abs(entries[1] - entries[3]) <= 1)
    checkLedger(state)
}

@Test func aFullLoopLosesNothing() throws {
    var state = try free()
    let cell = try bench(state, 1)
    let (x, y) = Plan.position(cell)
    // A olaria enche um círculo sem saída e depois para.
    let ring = [(1, 0, 0), (2, 0, 0), (3, 0, 1), (3, 1, 2), (2, 1, 2), (1, 1, 3)].map {
        Placement(Plan.cell(x + $0.0, y + $0.1)!, .belt, facing: $0.2)
    }
    build([Placement(cell, .pottery, facing: 0)] + ring, in: &state)
    run(&state, seconds: 60)
    let made = state.ledger.clayMade
    #expect(made > 0)
    run(&state, seconds: 20)
    #expect(state.ledger.clayMade == made)
    checkLedger(state)
}

@Test func tunnelsPairWithTheNearestMouth() throws {
    var state = try free()
    let cell = try bench(state, 1)
    build([
        Placement(cell, .pottery), Placement(cell + 1, .tunnelIn), Placement(cell + 5, .tunnelOut), Placement(cell + 6, .rubble),
    ], in: &state)
    run(&state, seconds: 20)
    #expect(state.ledger.clayBroken > 0)
    // Outra boca de entrada no meio toma o lugar da primeira.
    let broken = state.ledger.clayBroken
    build([Placement(cell + 3, .tunnelIn)], in: &state)
    run(&state, seconds: 20)
    #expect(state.ledger.clayBroken - broken <= 8)
    checkLedger(state)
}

// MARK: Máquinas

@Test func sawAndLatheMakeAHalfThatPointsSouth() throws {
    var state = try free()
    let cell = try bench(state, 1)
    // Serra: a metade oeste sai pela esquerda (norte), a leste pela direita (sul).
    build([
        Placement(cell, .pottery), Placement(cell + 1, .saw), Placement(cell + 1 - Plan.width, .rubble), Placement(cell + 1 + Plan.width, .belt, facing: 0),
        Placement(cell + 2 + Plan.width, .lathe), Placement(cell + 3 + Plan.width, .belt),
    ], in: &state)
    run(&state, seconds: 20)
    #expect(state.item(cell + 1 + Plan.width, 1) == "P0P0----")
    #expect(state.item(cell + 3 + Plan.width, 1) == "--P0P0--")
    checkLedger(state)
}

@Test func aSawWaitsForBothSides() throws {
    var state = try free()
    let cell = try bench(state, 1)
    build([Placement(cell, .pottery), Placement(cell + 1, .saw), Placement(cell + 1 - Plan.width, .rubble)], in: &state)
    run(&state, seconds: 20)
    #expect(state.trouble(cell + 1) == .noOutlet)
    #expect(state.ledger.clayBroken == 2)
}

@Test func mixingAddsPigments() throws {
    var state = try free()
    // Azul por cima, amarelo por baixo, e o verde fica pronto na frente.
    let blue = try middle(state, 5), yellow = try middle(state, 6)
    let spot = try #require(state.ground.indices.first { cell in
        let (x, y) = Plan.position(cell)
        return (-2...2).allSatisfy { dx in (-2...2).allSatisfy { dy in
            Plan.cell(x + dx, y + dy).map { state.ground[$0] == 0 && state.machines[$0] == .empty } ?? false } }
    })
    let block = [Placement(spot, .mixer), Placement(spot + 1, .belt)]
    let above = try #require(road(.pottery, from: blue, to: spot - Plan.width, in: state, avoiding: [spot, spot + 1, spot + Plan.width]))
    let below = try #require(road(.pottery, from: yellow, to: spot + Plan.width, in: state,
                                  avoiding: Set(above.map(\.cell)).union([spot, spot + 1, spot - Plan.width])))
    build(block + above + below + [Placement(spot - Plan.width, .belt, facing: 1), Placement(spot + Plan.width, .belt, facing: 3)], in: &state)
    run(&state, seconds: 60)
    #expect(state.item(spot + 1, 1) == .pot(3))
    checkLedger(state)
}

// MARK: Construção

@Test func buildingRules() throws {
    let state = try AzulejariaRules.newGame(options: .init(), seed: 5)
    let clay = try bench(state, 1), bare = try #require(state.ground.firstIndex(of: 0))
    #expect(AzulejariaRules.problem(Placement(clay, .pottery), in: state) == nil)
    #expect(AzulejariaRules.problem(Placement(bare, .pottery), in: state) == .needsDeposit)
    #expect(AzulejariaRules.problem(Placement(bare, .saw), in: state) == .locked)
    #expect(AzulejariaRules.problem(Placement(Plan.cell(28, 17)!, .belt), in: state) == .occupiedByDepot)
    #expect(AzulejariaRules.problem(Placement(Plan.count, .belt), in: state) == .outside)
    // Uma casa que não vale derruba a obra inteira.
    var copy = state
    #expect(!AzulejariaRules.apply(.edit([Placement(bare, .belt), Placement(bare + 1, .saw)]), to: &copy))
    #expect(copy == state)
}

@Test func theOrderOfConstructionDoesNotMatter() throws {
    var all = try free(9), oneByOne = all
    let cell = try bench(all, 1)
    let plan = [
        Placement(cell, .pottery), Placement(cell + 1, .splitter), Placement(cell + 2, .belt), Placement(cell + 3, .rubble),
        Placement(cell + 1 + Plan.width, .belt), Placement(cell + 2 + Plan.width, .belt, facing: 3),
    ]
    build(plan, in: &all)
    for placement in plan.reversed() { build([placement], in: &oneByOne) }
    run(&all, seconds: 30)
    run(&oneByOne, seconds: 30)
    #expect(all.items == oneByOne.items)
    #expect(all.ledger == oneByOne.ledger)
}

@Test func coinsBuyFasterBelts() throws {
    var state = try AzulejariaRules.newGame(options: .init(), seed: 5)
    let untouched = state
    #expect(!AzulejariaRules.apply(.upgrade(.belts), to: &state))
    #expect(state == untouched)
    build(try delivery(of: 1, in: state), in: &state)
    run(&state, seconds: 100)
    let price = try #require(state.price(.belts)), coins = state.coins, beat = state.beat
    #expect(coins >= price)
    #expect(AzulejariaRules.apply(.upgrade(.belts), to: &state))
    #expect(state.coins == coins - price)
    #expect(state.beat < beat)
    #expect(state.price(.belts)! > price)
}

// MARK: Partida

/// Com uma olaria só, a primeira encomenda sai em um minuto em qualquer mapa.
@Test func theFirstOrderUnlocksTheSaw() throws {
    for seed in 0..<12 as Range<UInt64> {
        var state = try AzulejariaRules.newGame(options: .init(), seed: seed)
        build(try delivery(of: 1, in: state), in: &state)
        run(&state, seconds: 60)
        #expect(state.completed >= 1, "semente \(seed)")
        #expect(state.tools.contains(.saw))
        checkLedger(state)
    }
}

@Test func endlessOrdersAreAlwaysPossible() throws {
    for seed in 0..<40 as Range<UInt64> {
        let state = try free(seed)
        #expect(Order.isPossible(state.order.tile))
        #expect(state.order.amount > 0)
        #expect(AzulejariaRules.status(of: state) == .playing)
    }
}

/// Obras ao acaso com tudo andando: determinismo, salvar no meio e contas certas.
@Test func randomFactoriesKeepTheBooks() throws {
    for seed in 0..<6 as Range<UInt64> {
        try checkRealtime(AzulejariaRules.self, options: .init(isFree: true), seed: seed, ticks: 60 * 60, input: { state, random in
            guard state.clock % 20 == 0 else { return nil }
            if random.chance(1, in: 30) { return .upgrade(Upgrade.allCases[random.int(below: 3)]) }
            // Perto das jazidas, para haver o que transportar.
            let cell = random.chance(1, in: 2) ? state.ground.indices.filter { state.ground[$0] != 0 }[random.int(below: 60)] : random.int(below: Plan.count)
            let tools = state.deposit(cell) != nil && random.chance(1, in: 2) ? [Machine.pottery] : Machine.allCases
            let machine = tools[random.int(below: tools.count)], facing = random.int(below: 4)
            let line = (0..<1 + random.int(below: 6)).compactMap { step -> Placement? in
                let at = cell + step * [1, Plan.width, -1, -Plan.width][facing]
                return state.machines.indices.contains(at) ? Placement(at, step == 0 ? machine : .belt, facing: facing) : nil
            }
            return .edit(line)
        }, invariant: { state in
            if state.clock % 30 == 0 { checkLedger(state) }
        })
    }
}

@Test func seedIsStableForever() throws {
    let state = try AzulejariaRules.newGame(options: .init(), seed: 7)
    #expect(state.ground.reduce(0) { ($0 &* 31 &+ Int($1)) % 1_000_003 } == 730_623)
}

// MARK: Traçado

/// Traços no canto do mapa. Esteiras passam por cima de jazidas, então não importa o que há embaixo.
private func at(_ x: Int, _ y: Int) -> Int { Plan.cell(x, y)! }

private func stroke(_ points: [(Int, Int)], in state: AzulejariaState) -> Route.Draft {
    var route = Route(from: at(points[0].0, points[0].1))
    for point in points.dropFirst() { route.move(to: at(point.0, point.1)) }
    return route.draft(in: state, facing: 0)
}

@Test func strokesTurnAndShorten() throws {
    let state = try free()
    let draft = stroke([(0, 0), (3, 0), (3, 2)], in: state)
    #expect(draft.problem == nil)
    #expect(draft.placements.map(\.facing) == [0, 0, 0, 1, 1, 1])
    // Voltar pelo mesmo caminho desfaz as últimas casas.
    #expect(stroke([(0, 0), (3, 0), (3, 2), (3, 0), (1, 0)], in: state).placements.map(\.cell) == [at(0, 0), at(1, 0)])
}

@Test func diagonalStrokesMakeOneCurve() throws {
    let state = try free()
    let hand = [(0, 0), (1, 0), (1, 1), (2, 1), (2, 2), (3, 2), (3, 3), (4, 3)]
    #expect(stroke(hand, in: state).placements.map(\.cell) == (0...3).map { at($0, 0) } + (1...3).map { at(3, $0) } + [at(4, 3)])
    // Um desvio de propósito, com pernas longas, fica como foi traçado.
    let detour = [(0, 0), (5, 0), (5, 1), (10, 1)]
    #expect(stroke(detour, in: state).placements.map(\.cell) == (0...5).map { at($0, 0) } + (5...10).map { at($0, 1) })
    let corner = [(0, 0), (5, 0), (5, 6), (9, 6)]
    #expect(stroke(corner, in: state).placements.count == 16)
}

@Test func strokesPassUnderWhatIsInTheWay() throws {
    var state = try free()
    build((0...5).map { Placement(at(4, $0), .belt, facing: 1) }, in: &state)
    let draft = stroke([(1, 2), (8, 2)], in: state)
    #expect(draft.problem == nil)
    #expect(draft.placements.map(\.machine) == [.belt, .belt, .tunnelIn, .tunnelOut, .belt, .belt, .belt])
    #expect(!draft.placements.contains { $0.cell == at(4, 2) })
    // Dois obstáculos com uma casa livre entre eles cabem em um túnel só.
    var pair = try free()
    build([4, 6].flatMap { x in (0...5).map { Placement(at(x, $0), .belt, facing: 1) } }, in: &pair)
    let long = stroke([(1, 2), (9, 2)], in: pair)
    #expect(long.problem == nil)
    #expect(long.placements.filter { $0.machine != .belt }.map(\.cell) == [at(3, 2), at(7, 2)])
    // Sem o túnel liberado, o traço para no obstáculo.
    var early = try AzulejariaRules.newGame(options: .init(), seed: 5)
    build((0...5).map { Placement(at(4, $0), .belt, facing: 1) }, in: &early)
    #expect(stroke([(1, 2), (8, 2)], in: early).problem == .blocked)
    // Seis casas ocupadas são demais para um túnel.
    build((4...9).map { Placement(at($0, 2), .belt, facing: 1) }, in: &state)
    #expect(stroke([(1, 2), (12, 2)], in: state).problem == .tunnelTooLong)
}

@Test func strokesJoinTheirEnds() throws {
    var state = try free()
    build([Placement(at(2, 2), .belt), Placement(at(3, 2), .belt), Placement(at(8, 2), .lathe), Placement(at(9, 5), .saw)], in: &state)
    // Do fim de uma esteira solta, continua para baixo; a máquina do fim não é trocada.
    let extended = stroke([(3, 2), (3, 5), (8, 5)], in: state)
    #expect(extended.placements.first == Placement(at(3, 2), .belt, facing: 1))
    #expect(stroke([(3, 2), (8, 2)], in: state).placements.map(\.cell) == (4...7).map { at($0, 2) })
    #expect(stroke([(9, 2), (9, 5)], in: state).problem == .noEntrance)
    // A primeira esteira já alimenta a segunda: para dividir é preciso um repartidor.
    #expect(stroke([(2, 2), (2, 6)], in: state).problem == .needsSplitter)
    #expect(stroke([(8, 2), (8, 6)], in: state).problem == .noExit)
    // Uma olaria solta vira para o traço; uma que já entrega, não.
    let clay = try middle(state, 1), (x, y) = Plan.position(clay)
    build([Placement(clay, .pottery)], in: &state)
    let turned = stroke([(x, y), (x, y + 1)], in: state)
    #expect(turned.placements.first == Placement(clay, .pottery, facing: 1))
    build([Placement(clay + 1, .belt)], in: &state)
    #expect(stroke([(x, y), (x, y + 1)], in: state).problem == .noExit)
}

/// Traços ao acaso entre obstáculos ao acaso: o que o jogo aceita leva mesmo do começo ao fim, e chega pelo
/// lado que a mão escolheu.
@Test func acceptedStrokesAlwaysConnect() throws {
    var random = SeededGenerator(seed: 11), accepted = 0, tunnels = 0
    for _ in 0..<4000 {
        var state = try free(5)
        let things: [Machine] = [.belt, .belt, .belt, .lathe, .glazer, .splitter, .tunnelIn, .tunnelOut]
        build((0..<14).map { _ in
            Placement(at(random.int(below: 12), random.int(below: 9)), things[random.int(below: things.count)], facing: random.int(below: 4))
        }, in: &state)
        var route = Route(from: at(random.int(below: 12), random.int(below: 9)))
        for _ in 0..<1 + random.int(below: 5) { route.move(to: at(random.int(below: 12), random.int(below: 9))) }
        let draft = route.draft(in: state, facing: 0), hand = route.cells
        guard draft.problem == nil, hand.count > 1 else { continue }
        if !draft.placements.isEmpty { build(draft.placements, in: &state) }
        accepted += 1
        func side(_ a: Int, _ b: Int) -> Int { (0..<4).first { Plan.neighbor(a, $0) == b }! }

        var cell = hand[0], heading = side(hand[0], hand[1]), steps = 0
        while cell != hand.last!, steps < 300 {
            steps += 1
            if state.machines[cell].isConveyor { heading = Int(state.facings[cell]) }
            if state.machines[cell] == .tunnelIn {
                tunnels += 1
                let ahead = (1...Plan.tunnelReach + 1).compactMap { distance -> Int? in
                    let (x, y) = Plan.position(cell)
                    return Plan.cell(x + [1, 0, -1, 0][heading] * distance, y + [0, 1, 0, -1][heading] * distance)
                }.filter { Int(state.facings[$0]) == heading && [.tunnelIn, .tunnelOut].contains(state.machines[$0]) }
                let exit = try #require(ahead.first)
                #expect(state.machines[exit] == .tunnelOut)
                cell = exit
            } else {
                let next = try #require(Plan.neighbor(cell, heading))
                #expect(state.exits(cell, toward: heading))
                #expect(state.enters(next, from: heading + 2))
                cell = next
            }
        }
        #expect(cell == hand.last!)
        #expect(heading == side(hand[hand.count - 2], hand[hand.count - 1]))
    }
    #expect(accepted > 300 && tunnels > 20, "\(accepted) traços, \(tunnels) túneis")
}

@Test func theEraserKeepsEveryCellItCrossed() {
    var trail = Trail(from: at(0, 0))
    for (x, y) in [(4, 0), (4, 3), (2, 3), (2, 0), (2, 5)] { trail.move(to: at(x, y)) }
    #expect(Set(trail.cells).count == trail.cells.count)
    #expect(trail.cells.count == 5 + 3 + 2 + 2 + 2)
}

/// Um torno mais rápido que a batida trabalhando por horas: a sobra não cresce sem fim.
@Test func aFastMachineOnASlowBeltRunsForever() throws {
    var state = try AzulejariaRules.newGame(options: .init(demand: .light, isFree: true), seed: 5)
    let cell = try middle(state, 1), width = Plan.width
    // Dinheiro para as quatro melhorias, vindo do depósito.
    build(try delivery(of: 1, in: state), in: &state)
    while state.level(.workshop) < Upgrade.topLevel {
        run(&state, seconds: 600)
        _ = AzulejariaRules.apply(.upgrade(.workshop), to: &state)
    }
    build([Placement(cell, .empty)] + (-1...1).flatMap { [Placement(cell + $0 - width, .pottery, facing: 1), Placement(cell + $0 + width, .pottery, facing: 3)] }
        + [Placement(cell - 1, .belt), Placement(cell, .belt), Placement(cell + 1, .lathe), Placement(cell + 2, .rubble)], in: &state)
    run(&state, seconds: 3 * 3600)
    checkLedger(state)
}

@Test func clayAtThePigmentInletIsReported() throws {
    var state = try free()
    let cell = try middle(state, 1)
    build([Placement(cell, .pottery), Placement(cell + 1, .glazer, facing: 1)], in: &state)
    run(&state, seconds: 5)
    #expect(state.trouble(cell + 1) == .wrongItem)
}

// MARK: Uma fábrica inteira

/// Constrói como o jogador: uma máquina por clique e o resto com traços.
private struct Foreman {
    var state: AzulejariaState

    mutating func put(_ machine: Machine, _ x: Int, _ y: Int) {
        #expect(AzulejariaRules.apply(.edit([Placement(at(x, y), machine)]), to: &state), "\(machine) em \(x), \(y)")
    }

    mutating func wire(_ points: (Int, Int)...) {
        let draft = stroke(points, in: state)
        #expect(draft.problem == nil, "\(points)")
        if !draft.placements.isEmpty { #expect(AzulejariaRules.apply(.edit(draft.placements), to: &state), "\(points)") }
    }

    /// Corta, gira e corta de novo, e junta dois quartos opostos: entra por (x + 2, y + 5) e sai de (x + 9, y + 5).
    mutating func diagonal(_ x: Int, _ y: Int) {
        put(.saw, x + 2, y + 5)
        put(.lathe, x + 4, y + 3)
        put(.saw, x + 5, y + 3)
        put(.rubble, x + 5, y + 4)
        put(.lathe, x + 4, y + 7)
        put(.saw, x + 5, y + 7)
        put(.rubble, x + 5, y + 6)
        put(.press, x + 9, y + 5)
        wire((x + 2, y + 5), (x + 2, y + 3), (x + 4, y + 3))
        wire((x + 2, y + 5), (x + 2, y + 7), (x + 4, y + 7))
        wire((x + 5, y + 3), (x + 5, y + 2), (x + 9, y + 2), (x + 9, y + 5))
        wire((x + 5, y + 7), (x + 5, y + 8), (x + 9, y + 8), (x + 9, y + 5))
    }
}

/// Xadrez de arco azul e pétala crua, com corte, giro, esmalte, prensa e túneis, no ritmo de uma olaria.
@Test func aWholeFactoryMakesTheCheckerboard() throws {
    var site = Foreman(state: try free(0))
    let (x, y) = (33, 17)
    site.diagonal(x, y)
    site.diagonal(x, y + 9)
    site.put(.lathe, x + 11, y + 14)
    site.put(.glazer, x + 13, y + 14)
    site.put(.press, x + 15, y + 10)
    site.wire((x + 9, y + 14), (x + 11, y + 14))
    site.wire((x + 11, y + 14), (x + 13, y + 14))
    site.wire((x + 13, y + 14), (x + 15, y + 14), (x + 15, y + 10))
    site.wire((x + 9, y + 5), (x + 15, y + 5), (x + 15, y + 10))
    site.wire((x + 15, y + 10), (50, 27), (50, 18), (31, 18))
    for (deposit, path) in [((39, 5), [(34, 5), (34, 22), (35, 22)]), ((26, 6), [(26, 31), (34, 31), (35, 31)]), ((20, 16), [(20, 32), (46, 32), (46, 31)])] {
        site.put(.pottery, deposit.0, deposit.1)
        site.wire(deposit, path[0], path[1], path[2])
    }
    run(&site.state, seconds: 60)
    let before = site.state.ledger.clayDelivered
    run(&site.state, seconds: 60)
    #expect((58...61).contains((site.state.ledger.clayDelivered - before) / 4))
    #expect(site.state.items.contains("A1P0A1P0"))
    #expect(site.state.machines.indices.allSatisfy { site.state.trouble($0) == nil })
    checkLedger(site.state)
}
