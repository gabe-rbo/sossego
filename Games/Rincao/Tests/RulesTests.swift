import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import RincaoRules

typealias Options = RincaoOptions
typealias State = RincaoState
typealias Move = RincaoMove

let everyVariant: [Options] = RincaoMap.allCases.flatMap { map in
    [
        Options(map: map), Options(players: 2, map: map, target: 7), .gentle.with(map: map, players: 3),
        Options(map: map, target: 13, spreadsNumbers: false, handLimit: 0, tradesWithPeople: false),
    ]
}

extension Options {
    func with(map: RincaoMap, players: Int) -> Options {
        var copy = self
        (copy.map, copy.players) = (map, players)
        return copy
    }
}

/// Um segundo juiz, que refaz as contas a partir do tabuleiro sem usar nada do que as regras guardam prontas.
enum Judge {
    static func check(_ state: State) {
        let table = state.table, terrain = table.terrain
        // Os bens se conservam.
        #expect(state.hands.reduce(table.bank, +) == Goods.each(Supply.bank))
        #expect(state.hands.allSatisfy { !$0.hasNegative } && !table.bank.hasNegative)
        #expect(state.hands.map(\.total) == table.handSizes)
        // As cartas também: no baú, nas mãos ou já jogadas.
        #expect(state.deck.count == table.deckCount && state.cards.map(\.total) == table.cardCounts)
        #expect(state.deck.count(where: { $0 == .feast }) + state.cards.map { $0[.feast] }.reduce(0, +) == 5)
        #expect(state.deck.count(where: { $0 == .sieve }) + state.cards.map { $0[.sieve] }.reduce(0, +) + table.sieves.reduce(0, +) == 14)
        #expect((state.cards[state.turn] - state.fresh).hasNegative == false)
        for seat in table.seats {
            let mine = table.buildings.indices.filter { table.owner(ofCorner: $0) == seat }
            #expect(mine.count(where: table.isTown) == table.townCount[seat] && table.townCount[seat] <= 4)
            #expect(mine.count(where: { !table.isTown($0) }) == table.ranchCount[seat] && table.ranchCount[seat] <= 5)
            #expect(table.roads.count(where: { Int($0) == seat }) == table.roadCount[seat] && table.roadCount[seat] <= 15)
            var income = SIMD8<Float>.zero
            for corner in mine {
                for tile in table.lands.indices where terrain.cornersOfTile[tile].contains(corner) {
                    guard let good = table.lands[tile] else { continue }
                    let ways = (1...6).flatMap { a in (1...6).map { a + $0 } }.count { $0 == table.numbers[tile] }
                    income[good.rawValue] += Float(ways * (table.isTown(corner) ? 2 : 1))
                }
            }
            #expect(income == table.income[seat])
            for good in Good.allCases {
                let ports = table.ports.filter { port in mine.contains { terrain.ends[port.edge][0] == $0 || terrain.ends[port.edge][1] == $0 } }
                #expect(table.rate(seat, good) == (ports.contains { $0.good == good } ? 2 : ports.contains { $0.good == nil } ? 3 : 4))
            }
            // O que cada um pensa da mão dos outros soma a mão certa, e a própria é exata.
            for watcher in table.seats {
                #expect(abs(state.estimates[watcher][seat].sum() - Float(table.handSizes[seat])) < 0.01)
            }
            #expect(state.estimates[seat][seat] == state.hands[seat].floats)
        }
        for corner in table.buildings.indices where table.buildings[corner] >= 0 {
            #expect((0..<3).allSatisfy { let next = terrain.nextToCorner[corner][$0]; return next < 0 || table.buildings[next] < 0 })
        }
        if let holder = table.longRoadHolder { #expect(longestRoad(table, holder) >= 5) }
        if let holder = table.sieveHolder { #expect(table.sieves[holder] == table.sieves.max() && table.sieves[holder] >= 3) }
    }

    /// Experimenta todos os passeios, com os trechos como pares de pontos do mapa.
    static func longestRoad(_ table: RincaoTable, _ seat: Int) -> Int {
        let terrain = table.terrain
        typealias Road = Set<Terrain.Point>
        let roads = table.roads.indices.filter { table.owner(ofEdge: $0) == seat }.map {
            Road([terrain.corners[terrain.ends[$0][0]], terrain.corners[terrain.ends[$0][1]]])
        }
        let blocked = Set(table.buildings.indices.filter { table.owner(ofCorner: $0).map { $0 != seat } ?? false }.map { terrain.corners[$0] })
        func extend(_ tip: Terrain.Point, _ left: [Road]) -> Int {
            if blocked.contains(tip) { return 0 }
            return left.indices.filter { left[$0].contains(tip) }.map { index in
                var rest = left
                let road = rest.remove(at: index)
                return 1 + extend(road.subtracting([tip]).first!, rest)
            }.max() ?? 0
        }
        return roads.indices.flatMap { index -> [Int] in
            var rest = roads
            let road = rest.remove(at: index)
            return road.map { 1 + extend($0, rest) }
        }.max() ?? 0
    }
}

extension InlineArray where Element: Equatable {
    func contains(_ item: Element) -> Bool { indices.contains { self[$0] == item } }
}

/// Uma posição de meio de jogo escolhida a dedo.
struct Scene {
    var state: State

    /// Todos fundam nos primeiros lugares livres, e a vez é do lugar 0, já com os dados lançados.
    init(_ options: Options = Options(), seed: UInt64 = 5) throws {
        state = try RincaoRules.newGame(options: options, seed: seed)
        while state.table.isFounding { play(RincaoRules.legalMoves(in: state)[0]) }
        state.table.turn = 0
        state.table.phase = .main
        state.table.hasRolled = true
        for seat in state.table.seats { give(seat, Goods()) }
    }

    mutating func give(_ seat: Int, _ goods: Goods) {
        state.table.bank += state.hands[seat]
        state.hands[seat] = goods
        state.table.bank -= goods
        state.table.handSizes[seat] = goods.total
        for watcher in state.table.seats { state.estimates[watcher][seat] = goods.floats }
    }

    mutating func hold(_ seat: Int, _ card: Card) {
        state.deck.remove(at: state.deck.firstIndex(of: card)!)
        state.table.deckCount -= 1
        state.cards[seat][card] += 1
        state.table.cardCounts[seat] += 1
    }

    /// Limpa o mapa.
    mutating func clear() {
        state.table.buildings = state.table.buildings.map { _ in -1 }
        state.table.roads = state.table.roads.map { _ in -1 }
        for seat in state.table.seats {
            (state.table.ranchCount[seat], state.table.townCount[seat], state.table.roadCount[seat], state.table.roadLengths[seat]) = (0, 0, 0, 0)
            state.table.income[seat] = .zero
            state.table.rates[seat] = SIMD8(repeating: 4)
        }
    }

    mutating func play(_ move: Move, _ place: SourceLocation = #_sourceLocation) {
        if let next = RincaoRules.applying(move, to: state) { state = next } else { Issue.record("ilegal: \(move)", sourceLocation: place) }
    }

    func refuses(_ move: Move) -> Bool { RincaoRules.applying(move, to: state) == nil }

    /// Um caminho de beiras seguidas em volta de dois terrenos vizinhos.
    func path(_ count: Int) -> (edges: [Int], corners: [Int]) {
        let terrain = state.table.terrain
        func walk(_ edges: [Int], _ corners: [Int]) -> (edges: [Int], corners: [Int])? {
            if edges.count == count { return (edges, corners) }
            for slot in 0..<3 {
                let edge = terrain.edgesOfCorner[corners.last!][slot], next = terrain.nextToCorner[corners.last!][slot]
                if edge >= 0, !corners.contains(next), let found = walk(edges + [edge], corners + [next]) { return found }
            }
            return nil
        }
        return walk([], [0])!
    }
}

@Suite struct MapTests {
    @Test(arguments: RincaoMap.allCases) func isWellFormed(map: RincaoMap) {
        let terrain = map.terrain
        #expect(terrain.tiles.count == 19)
        // Euler: cantos - beiras + faces = 1, com a lagoa contando como uma face que não é terreno.
        #expect(terrain.corners.count - terrain.ends.count + 19 + terrain.lakes.count == 1)
        for (edge, pair) in terrain.ends.enumerated() {
            for side in 0..<2 {
                let slots = (0..<3).filter { terrain.edgesOfCorner[pair[side]][$0] == edge }
                #expect(slots.count == 1 && terrain.nextToCorner[pair[side]][slots[0]] == pair[1 - side])
            }
        }
        for (corner, tiles) in terrain.tilesOfCorner.enumerated() {
            #expect((0..<3).filter { tiles[$0] >= 0 }.map { tiles[$0] }.sorted()
                == terrain.tiles.indices.filter { terrain.cornersOfTile[$0].contains(corner) })
        }
        // A margem é uma volta só, sem repetir.
        #expect(Set(terrain.shore).count == terrain.shore.count)
        for (a, b) in zip(terrain.shore, terrain.shore.dropFirst() + [terrain.shore[0]]) {
            #expect(terrain.ends[b].contains(terrain.ends[a][0]) || terrain.ends[b].contains(terrain.ends[a][1]))
        }
        let single = terrain.ends.indices.filter { edge in
            terrain.cornersOfTile.count { $0.contains(terrain.ends[edge][0]) && $0.contains(terrain.ends[edge][1]) } == 1
        }
        #expect(single.count == terrain.shore.count + 6 * terrain.lakes.count)
        #expect(terrain.ends.count <= 128)
    }

    @Test(arguments: everyVariant) func boardsAreFair(options: Options) throws {
        for seed in 0..<30 {
            let table = try RincaoRules.newGame(options: options, seed: UInt64(seed)).table
            #expect(table.lands.count { $0 == nil } == 1 && table.numbers[table.saci] == 0 && table.lands[table.saci] == nil)
            #expect(Set(table.ports.flatMap { [table.terrain.ends[$0.edge][0], table.terrain.ends[$0.edge][1]] }).count == 18)
            guard options.spreadsNumbers else { continue }
            for a in table.lands.indices {
                for b in table.lands.indices where table.terrain.areNeighbors(a, b) {
                    #expect(table.numbers[a] != table.numbers[b])
                    #expect(![6, 8].contains(table.numbers[a]) || ![6, 8].contains(table.numbers[b]))
                }
            }
        }
    }

    @Test func seedIsStableForever() throws {
        let table = try RincaoRules.newGame(options: .classic, seed: 7).table
        let text = zip(table.lands, table.numbers).map { "\($0.map { "\($0)" } ?? "-")\($1)" }.joined(separator: " ")
        #expect(text == "milk3 wood9 stone5 corn10 wood12 corn11 corn2 stone6 milk4 milk8 wood10 wood11 -0 milk5 stone9 clay3 clay6 corn4 clay8")
        #expect(table.ports.map(\.edge) == [28, 47, 69, 68, 65, 33, 20, 0, 15] && table.first == 0)
    }
}

@Suite struct RulesTests {
    @Test(arguments: everyVariant) func randomGamesKeepTheContract(options: Options) throws {
        for seed in 0..<6 {
            try checkRules(RincaoRules.self, options: options, seed: UInt64(seed), maxMoves: 500, choose: { state, random in
                // Construir sempre que dá leva a partida mais longe que o puro acaso.
                let moves = RincaoRules.legalMoves(in: state)
                let builds = moves.filter { if case .found = $0 { true } else if case .upgrade = $0 { true } else if case .pave = $0 { true } else { $0 == .buyCard } }
                return random.element(of: builds.isEmpty || random.chance(1, in: 4) ? moves : builds)
            }, invariant: Judge.check)
        }
    }

    @Test func foundersGoOutAndBack() throws {
        for players in 2...4 {
            var state = try RincaoRules.newGame(options: Options(players: players), seed: 3), order: [Int] = []
            while state.table.isFounding {
                if state.table.phase == .foundRanch { order.append(state.turn) }
                state = try #require(RincaoRules.applying(RincaoRules.legalMoves(in: state)[0], to: state))
            }
            let out = (0..<players).map { (state.table.first + $0) % players }
            #expect(order == out + out.reversed())
            #expect(state.turn == state.table.first && state.table.phase == .roll && state.table.turns == 0)
            #expect(state.hands.contains { !$0.isEmpty })
        }
    }

    @Test func buildingCostsAndPieces() throws {
        var scene = try Scene()
        #expect(scene.refuses(.buyCard))
        let ranch = scene.state.table.townSpots(0)[0]
        #expect(scene.refuses(.upgrade(ranch)))
        scene.give(0, Price.town + Price.card)
        scene.play(.upgrade(ranch))
        #expect(scene.state.hands[0] == Price.card && scene.state.table.points(0) == 3)
        #expect(scene.refuses(.upgrade(ranch)))
        scene.play(.buyCard)
        #expect(scene.state.hands[0].isEmpty && scene.state.table.cardCounts[0] == 1)
        scene.give(0, Price.road)
        let road = scene.state.table.roadSpots(0)[0]
        scene.play(.pave(road))
        #expect(scene.state.table.owner(ofEdge: road) == 0 && scene.refuses(.pave(road)))
        // Longe das próprias estradas não vale.
        scene.give(0, Price.road + Price.ranch)
        let far = scene.state.table.roads.indices.first { scene.state.table.roads[$0] < 0 && !scene.state.table.canPave(0, $0) }!
        #expect(scene.refuses(.pave(far)))
        let open = scene.state.table.buildings.indices.first { scene.state.table.isOpen($0) && !scene.state.table.hasRoad(0, at: $0) }!
        #expect(scene.refuses(.found(open)))
    }

    @Test func productionPaysRanchesAndTowns() throws {
        var scene = try Scene()
        scene.clear()
        let tile = scene.state.table.lands.indices.first { scene.state.table.lands[$0] == .corn }!
        let ring = scene.state.table.terrain.cornersOfTile[tile], number = scene.state.table.numbers[tile]
        scene.state.table.putRanch(0, ring[0])
        scene.state.table.putRanch(1, ring[2])
        scene.state.table.putTown(1, ring[2])
        // Outros terrenos com o mesmo número podem render junto: conta só o milho.
        let twin = scene.state.table.lands.indices.first { $0 != tile && scene.state.table.numbers[$0] == number }
        scene.state.table.saci = twin ?? scene.state.table.saci
        var fed = scene.state
        fed.produce(number)
        #expect(fed.hands[0] == Goods([.corn: 1]) && fed.hands[1] == Goods([.corn: 2]))
        // Onde está o Saci não sai nada.
        fed = scene.state
        fed.table.saci = tile
        fed.produce(number)
        #expect(fed.hands[0][.corn] == 0 && fed.hands[1][.corn] == 0)
        // Armazém curto para dois: ninguém leva. Curto para um: leva o que há.
        scene.give(3, Goods([.corn: 17]))
        fed = scene.state
        fed.produce(number)
        #expect(fed.hands[0].isEmpty && fed.hands[1].isEmpty && fed.table.bank[.corn] == 2)
        scene.give(3, Goods([.corn: 18]))
        scene.state.table.buildings[ring[0]] = -1
        fed = scene.state
        fed.produce(number)
        #expect(fed.hands[1] == Goods([.corn: 1]))
    }

    @Test func sevenTakesHalfOfBigHands() throws {
        for (limit, left) in [(7, [4, 7, 5]), (9, [8, 7, 5]), (0, [8, 7, 10])] {
            var scene = try Scene(Options(players: 3, handLimit: limit))
            scene.give(0, Goods([.wood: 8]))
            scene.give(1, Goods([.clay: 7]))
            scene.give(2, Goods([.corn: 6, .milk: 4]))
            scene.state.table.phase = .roll
            // Procura um 7.
            while case .main = RincaoRules.applying(.roll, to: scene.state)!.table.phase { _ = scene.state.dice.next() }
            scene.play(.roll)
            while case .discard(let owed) = scene.state.table.phase {
                let seat = scene.state.table.decider!
                #expect(owed[seat] == scene.state.hands[seat].total / 2)
                #expect(scene.refuses(.discard(Goods([.stone: owed[seat]]))) && scene.refuses(.haunt(tile: 0, victim: nil)))
                scene.play(.discard(RincaoRules.discards(scene.state.hands[seat], owed[seat])[0]))
            }
            #expect(scene.state.hands.map(\.total) == left && scene.state.table.phase == .haunt)
        }
    }

    @Test func saciMovesAndSteals() throws {
        var scene = try Scene()
        scene.give(1, Goods([.stone: 1]))
        scene.state.table.phase = .haunt
        #expect(scene.refuses(.haunt(tile: scene.state.table.saci, victim: nil)))
        let tile = scene.state.table.hauntable.first { scene.state.table.neighbors(ofTile: $0).contains(1) }!
        #expect(scene.refuses(.haunt(tile: tile, victim: nil)) && scene.refuses(.haunt(tile: tile, victim: 2)))
        scene.play(.haunt(tile: tile, victim: 1))
        #expect(scene.state.hands[0] == Goods([.stone: 1]) && scene.state.hands[1].isEmpty && scene.state.table.phase == .main)
    }

    @Test func saciSparesBeginners() throws {
        var scene = try Scene(Options(sparesBeginners: true))
        scene.state.table.phase = .haunt
        #expect(scene.state.table.hauntable.allSatisfy { scene.state.table.neighbors(ofTile: $0).allSatisfy { $0 == 0 } })
        let free = try Scene()
        #expect(free.state.table.hauntable.count == 18)
    }

    @Test func evenDiceFollowTheOdds() throws {
        var state = try RincaoRules.newGame(options: Options(evenDice: true), seed: 1), counts: [Int: Int] = [:]
        for _ in 0..<3000 {
            let (a, b) = state.roll()
            counts[a + b, default: 0] += 1
        }
        #expect(abs(counts[7]! - 500) < 25 && abs(counts[2]! - 83) < 25)
    }

    // MARK: Trocas

    @Test func storeUsesTheBestPort() throws {
        var scene = try Scene()
        scene.clear()
        scene.give(0, Goods([.wood: 4]))
        scene.play(.exchange(give: .wood, take: .stone))
        #expect(scene.state.hands[0] == Goods([.stone: 1]))
        let any = scene.state.table.ports.first { $0.good == nil }!, wood = scene.state.table.ports.first { $0.good == .wood }!
        scene.state.table.putRanch(0, scene.state.table.terrain.ends[any.edge][0])
        scene.give(0, Goods([.wood: 5]))
        scene.play(.exchange(give: .wood, take: .clay))
        #expect(scene.state.hands[0] == Goods([.wood: 2, .clay: 1]) && scene.refuses(.exchange(give: .wood, take: .clay)))
        scene.state.table.putRanch(0, scene.state.table.terrain.ends[wood.edge][0])
        scene.play(.exchange(give: .wood, take: .clay))
        #expect(scene.state.hands[0] == Goods([.clay: 2]))
        // O armazém não dá o que não tem.
        scene.give(0, Goods([.wood: 2]))
        scene.give(1, Goods([.corn: 19]))
        #expect(scene.refuses(.exchange(give: .wood, take: .corn)))
    }

    @Test func offersAreAnsweredInOrder() throws {
        var scene = try Scene()
        scene.give(0, Goods([.wood: 2]))
        scene.give(2, Goods([.stone: 1]))
        scene.give(3, Goods([.stone: 1, .milk: 1]))
        let offer = Offer(give: Goods([.wood: 1]), take: Goods([.stone: 1]))
        scene.play(.offer(offer))
        #expect(scene.state.table.decider == 1 && scene.refuses(.reply(.yes)))
        scene.play(.reply(.no))
        scene.play(.reply(.yes))
        let counter = Offer(give: Goods([.wood: 2]), take: Goods([.stone: 1, .milk: 1]))
        #expect(scene.refuses(.reply(.counter(Offer(give: Goods([.wood: 1]), take: Goods([.clay: 1]))))))
        scene.play(.reply(.counter(counter)))
        #expect(scene.state.table.decider == 0 && scene.refuses(.settle(with: 1)) && scene.refuses(.endTurn))
        var other = scene
        scene.play(.settle(with: 2))
        #expect(scene.state.hands[0] == Goods([.wood: 1, .stone: 1]) && scene.state.hands[2] == Goods([.wood: 1]))
        #expect(scene.refuses(.offer(offer)))
        other.play(.settle(with: 3))
        #expect(other.state.hands[0] == Goods([.stone: 1, .milk: 1]) && other.state.hands[3] == Goods([.wood: 2]))
    }

    @Test func refusedOffersEndAlone() throws {
        var scene = try Scene(Options(players: 2))
        scene.give(0, Goods([.wood: 5]))
        #expect(scene.refuses(.offer(Offer(give: Goods([.wood: 1]), take: Goods()))))
        #expect(scene.refuses(.offer(Offer(give: Goods([.wood: 2]), take: Goods([.wood: 1])))))
        for count in 1...Supply.offers {
            scene.play(.offer(Offer(give: Goods([.wood: 1]), take: Goods([.stone: count]))))
            scene.play(.reply(.no))
            #expect(scene.state.table.phase == .main)
        }
        #expect(scene.refuses(.offer(Offer(give: Goods([.wood: 2]), take: Goods([.stone: 1])))))
        var closed = try Scene(Options(tradesWithPeople: false))
        closed.give(0, Goods([.wood: 5]))
        #expect(closed.refuses(.offer(Offer(give: Goods([.wood: 1]), take: Goods([.stone: 1])))))
    }

    // MARK: Cartas

    @Test func cardsWaitOneTurnAndOnePerTurn() throws {
        var scene = try Scene()
        scene.state.deck.removeAll { $0 == .sieve }
        scene.state.deck.append(.sieve)
        scene.give(0, Price.card)
        scene.play(.buyCard)
        #expect(scene.refuses(.playSieve))
        scene.hold(0, .plenty)
        scene.play(.playPlenty(.stone, .stone))
        #expect(scene.state.hands[0] == Goods([.stone: 2]))
        scene.hold(0, .broker)
        #expect(scene.refuses(.playBroker(.corn)))
        scene.play(.endTurn)
        #expect(scene.refuses(.playSieve))
        scene.state.table.turn = 0
        // Antes dos dados também vale, e a vez continua nos dados.
        scene.play(.playSieve)
        let tile = scene.state.table.hauntable.first { scene.state.table.victims(at: $0).isEmpty }!
        scene.play(.haunt(tile: tile, victim: nil))
        #expect(scene.state.table.phase == .roll && scene.state.table.sieves[0] == 1)
    }

    @Test func brokerTakesAllOfOneGood() throws {
        var scene = try Scene()
        scene.give(1, Goods([.corn: 3, .milk: 1]))
        scene.give(3, Goods([.corn: 2]))
        scene.hold(0, .broker)
        scene.play(.playBroker(.corn))
        #expect(scene.state.hands[0] == Goods([.corn: 5]) && scene.state.hands[1] == Goods([.milk: 1]) && scene.state.hands[3].isEmpty)
    }

    @Test func roadworkIsFreeAndNeverGetsStuck() throws {
        var scene = try Scene()
        scene.hold(0, .roadwork)
        scene.play(.playRoadwork)
        #expect(scene.refuses(.endTurn))
        scene.play(.pave(scene.state.table.roadSpots(0)[0]))
        #expect(scene.state.table.phase == .freeRoads(1))
        scene.play(.pave(scene.state.table.roadSpots(0)[0]))
        #expect(scene.state.table.phase == .main && scene.state.hands[0].isEmpty)
        // Com uma estrada só no estoque, acaba depois dela. Sem nenhuma, a carta não sai.
        var last = try Scene()
        last.hold(0, .roadwork)
        last.state.table.roadCount[0] = 14
        last.play(.playRoadwork)
        last.play(.pave(last.state.table.roadSpots(0)[0]))
        #expect(last.state.table.phase == .main)
        last.state.table.hasPlayedCard = false
        last.hold(0, .roadwork)
        #expect(last.refuses(.playRoadwork))
    }

    // MARK: Títulos e fim

    @Test func longRoadGoesToTheLongest() throws {
        var scene = try Scene()
        scene.clear()
        let path = scene.path(6)
        for edge in path.edges.prefix(4) { scene.state.table.putRoad(0, edge) }
        #expect(scene.state.table.longRoadHolder == nil)
        scene.state.table.putRoad(0, path.edges[4])
        #expect(scene.state.table.longRoadHolder == 0 && scene.state.table.points(0) == 2)
        // Outro com cinco não toma o título; cortar a estrada no meio o entrega.
        let free = scene.state.table.terrain.tiles.indices.first { tile in
            (0..<6).allSatisfy { !path.corners.contains(scene.state.table.terrain.cornersOfTile[tile][$0]) }
        }!
        let ring = scene.state.table.terrain.cornersOfTile[free]
        for index in 0..<5 {
            let edge = scene.state.table.terrain.ends.indices.first {
                scene.state.table.terrain.ends[$0].contains(ring[index]) && scene.state.table.terrain.ends[$0].contains(ring[index + 1])
            }!
            scene.state.table.putRoad(1, edge)
        }
        #expect(scene.state.table.roadLengths[1] == 5 && scene.state.table.longRoadHolder == 0)
        scene.state.table.putRanch(2, path.corners[2])
        #expect(scene.state.table.roadLengths[0] == 3 && scene.state.table.longRoadHolder == 1)
    }

    @Test func brokenRoadWithATieLeavesNoHolder() throws {
        var table = try Scene().state.table
        table.roadLengths = [6, 5, 5, 0]
        table.awardLongRoad()
        #expect(table.longRoadHolder == 0)
        table.roadLengths[0] = 3
        table.awardLongRoad()
        #expect(table.longRoadHolder == nil)
        table.roadLengths = [6, 6, 5, 0]
        table.awardLongRoad()
        #expect(table.longRoadHolder == nil)
        table.roadLengths[1] = 7
        table.awardLongRoad()
        #expect(table.longRoadHolder == 1)
    }

    /// Redes ao acaso, com voltas, ramos e cortes.
    @Test func roadLengthMatchesTheJudge() throws {
        var random = SeededGenerator(seed: 11)
        for round in 0..<400 {
            var scene = try Scene(Options(map: RincaoMap.allCases[round % 3]))
            scene.clear()
            var table = scene.state.table
            table.buildings[random.int(below: table.buildings.count)] = 0
            for _ in 0..<(3 + random.int(below: 11)) {
                if let edge = random.element(of: table.roadSpots(0)) { table.roads[edge] = 0 }
            }
            for _ in 0..<random.int(below: 5) { table.buildings[random.int(below: table.buildings.count)] = Int8(2 * random.int(below: 3)) }
            #expect(table.roadLength(0) == Judge.longestRoad(table, 0))
        }
    }

    @Test func manySievesNeedMoreToChangeHands() throws {
        var table = try Scene().state.table
        for _ in 0..<2 { table.addSieve(0) }
        #expect(table.sieveHolder == nil)
        table.addSieve(0)
        #expect(table.sieveHolder == 0)
        for _ in 0..<3 { table.addSieve(1) }
        #expect(table.sieveHolder == 0)
        table.addSieve(1)
        #expect(table.sieveHolder == 1)
    }

    @Test func hiddenFeastsWinOnlyOnYourTurn() throws {
        var scene = try Scene(Options(target: 7))
        for _ in 0..<4 { scene.hold(0, .feast) }
        scene.hold(1, .feast)
        #expect(scene.state.fullPoints(0) == 6 && scene.state.table.points(0) == 2)
        // O sétimo ponto chega na vez de outro: a vitória espera a vez dele.
        scene.state.cards[0][.feast] += 1
        scene.state.table.turn = 2
        scene.play(.endTurn)
        #expect(RincaoRules.status(of: scene.state) == .playing)
        scene.play(.roll)
        scene.state.table.phase = .main
        scene.play(.endTurn)
        #expect(RincaoRules.status(of: scene.state) == .finished(.won(by: [Seat(0)])))
        #expect(RincaoRules.legalMoves(in: scene.state).isEmpty)
    }

    // MARK: O que fica escondido

    @Test func observationHidesWhatIsHidden() throws {
        var scene = try Scene()
        scene.give(0, Goods([.wood: 1]))
        scene.give(1, Goods([.corn: 2, .stone: 2]))
        scene.hold(1, .feast)
        let before = RincaoRules.observation(of: scene.state, for: Seat(0))
        var other = scene.state
        other.deck.reverse()
        _ = other.dice.next()
        _ = other.theft.next()
        other.cards[1] = Cards([.sieve: 1])
        other.hands[1] = Goods([.corn: 4])
        other.estimates[1][0] = .zero
        #expect(RincaoRules.observation(of: other, for: Seat(0)) == before)
        #expect(RincaoRules.observation(of: other, for: Seat(1)) != RincaoRules.observation(of: scene.state, for: Seat(1)))
    }

    @Test func onlyThiefAndVictimKnowTheTheft() throws {
        var scene = try Scene()
        scene.give(1, Goods([.corn: 2, .stone: 2]))
        scene.state.steal(from: 1)
        let good = scene.state.lastTheft!.good.rawValue
        #expect(scene.state.estimates[0][0][good] == 1 && scene.state.estimates[1][0][good] == 1)
        #expect(scene.state.estimates[2][0][Good.corn.rawValue] == 0.5 && scene.state.estimates[2][1][Good.corn.rawValue] == 1.5)
        #expect(RincaoRules.observation(of: scene.state, for: Seat(2)).lastTheft == nil)
        #expect(RincaoRules.observation(of: scene.state, for: Seat(1)).lastTheft != nil)
    }

    @Test func undoStopsAtNews() throws {
        let scene = try Scene()
        func reveals(_ move: Move) -> Bool { RincaoRules.reveals(move, from: scene.state, to: scene.state) }
        #expect(reveals(.roll) && reveals(.buyCard) && reveals(.reply(.no)) && reveals(.haunt(tile: 1, victim: 1)))
        #expect(!reveals(.pave(0)) && !reveals(.exchange(give: .wood, take: .clay)) && !reveals(.haunt(tile: 1, victim: nil)))
    }
}
