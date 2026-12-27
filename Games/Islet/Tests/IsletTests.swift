import IsletRules
import SuiteCore
import SuiteTestSupport
import Testing

private typealias Rules = IsletRules

private let size = IsletState.size

/// Uma ilha toda de relva, sem nada construído.
private func meadow(hand: [Building: Int] = [:]) throws -> IsletState {
    var state = try Rules.newGame(options: IsletOptions(), seed: 1)
    state.grounds = Array(repeating: .grass, count: size.count)
    state.hand = Building.allCases.map { hand[$0] ?? 0 }
    return state
}

private func moves(_ state: IsletState) -> [IsletMove] {
    if !state.offer.isEmpty { return [.take(0), .take(1)] }
    var all: [IsletMove] = state.canSail ? [.sail] : []
    for building in Building.allCases where state.count(building) > 0 {
        all += size.points.filter { Rules.canBuild(building, at: $0, in: state) }.map { .build(building, $0) }
    }
    return all
}

@Suite struct IsletTests {
    @Test func seedIsStableForever() throws {
        let state = try Rules.newGame(options: IsletOptions(), seed: 7)
        let rows = (0..<size.rows).map { row in
            state.grounds[row * size.columns..<(row + 1) * size.columns].map { "\($0.rawValue)" }.joined()
        }
        #expect(rows == [
            "0000000000000", "0111110000000", "0122210000000", "0122231000000", "0122222101000", "0142222213110",
            "0144222223210", "0142222222210", "0122233222210", "0011111111110", "0000000000000",
        ])
    }

    @Test func everyIslandHasRoomAndASeaAround() throws {
        for seed in UInt64(1)...500 {
            let state = try Rules.newGame(options: IsletOptions(), seed: seed)
            #expect(state.grounds.count { $0 == .grass } >= 12, "semente \(seed)")
            #expect(state.grounds.count { $0 == .sand } >= 6)
            for point in size.points where point.row == 0 || point.column == 0 {
                #expect(state.grounds[size.index(point)] == .sea)
            }
        }
    }

    @Test func aBuildingIsWorthItsNeighbourhood() throws {
        var state = try meadow(hand: [.house: 3, .market: 1])
        state = try #require(Rules.applying(.build(.house, GridPoint(5, 5)), to: state))
        #expect(state.score == 2)
        state = try #require(Rules.applying(.build(.house, GridPoint(5, 7)), to: state))
        #expect(state.score == 2 + 4)
        // O mercado vale 1, mais 3 por casa a até duas casas de distância.
        #expect(Rules.value(of: .market, at: GridPoint(5, 6), in: state).total == 7)
        #expect(Rules.value(of: .market, at: GridPoint(5, 10), in: state).total == 1)
    }

    @Test func terrainCountsOnlyWhileFree() throws {
        var state = try meadow(hand: [.sawmill: 1])
        state.grounds[size.index(GridPoint(4, 4))] = .woods
        state.grounds[size.index(GridPoint(4, 5))] = .woods
        #expect(Rules.value(of: .sawmill, at: GridPoint(5, 5), in: state).total == 5)
        #expect(Rules.applying(.build(.sawmill, GridPoint(4, 4)), to: state) == nil)
        #expect(Rules.applying(.build(.quarry, GridPoint(5, 5)), to: state) == nil)
    }

    @Test func reachingTheGoalOffersTwoPacks() throws {
        var state = try meadow(hand: [.house: 6])
        var number = 0
        while state.offer.isEmpty {
            state = try #require(Rules.applying(.build(.house, GridPoint(5, 3 + number)), to: state))
            number += 1
        }
        #expect(state.offer.count == 2 && state.goal > 12)
        #expect(Rules.applying(.build(.house, GridPoint(1, 1)), to: state) == nil)
        let held = state.hand.reduce(0, +)
        let pack = state.offer[1]
        state = try #require(Rules.applying(.take(1), to: state))
        #expect(state.hand.reduce(0, +) == held + pack.buildings.count)
    }

    @Test func sailingNeedsPointsOnThisIsland() throws {
        var state = try meadow()
        #expect(Rules.applying(.sail, to: state) == nil)
        #expect(Rules.status(of: state) == .finished(.lost))
        state.islandScore = state.sailingScore
        state.score = 5
        #expect(Rules.status(of: state) == .playing)
        let next = try #require(Rules.applying(.sail, to: state))
        #expect(next.island == 2 && next.islandScore == 0 && next.score == 5 && next.count(.house) == 2)
        #expect(Rules.reveals(.sail, from: state, to: next))
    }

    @Test func theVillageCanBeClosedWithBuildingsInHand() throws {
        var state = try meadow(hand: [.sawmill: 2])
        state.score = 40
        state.goal = 100
        let closed = try #require(Rules.applying(.finish, to: state))
        #expect(Rules.status(of: closed) == .finished(.lost) && closed.score == 40)
        #expect(Rules.applying(.build(.sawmill, GridPoint(5, 5)), to: closed) == nil)
        #expect(Rules.applying(.finish, to: closed) == nil)
    }

    @Test func randomGamesEndAndSurviveSaving() throws {
        for seed in UInt64(1)...30 {
            let match = try checkRules(
                Rules.self, seed: seed, maxMoves: 2_000,
                choose: { state, random in random.element(of: moves(state)) },
                invariant: { state in
                    #expect(state.hand.allSatisfy { $0 >= 0 })
                    #expect(zip(state.grounds, state.buildings).allSatisfy { ground, building in
                        building.map { $0.grounds.contains(ground) } ?? true
                    })
                })
            #expect(match.status.isFinished, "semente \(seed)")
        }
    }
}
