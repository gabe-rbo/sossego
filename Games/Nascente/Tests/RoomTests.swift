@testable import NascenteRules
import SuiteCore
import SuiteTestSupport
import Testing

struct RoomTests {
    @Test func everySeatSeesOnlyItsOwn() throws {
        for options in variants() {
            for seed in 0..<2 {
                try checkRoom(Rules.self, options: options, seed: UInt64(seed), rotates: true, maxMoves: 350, imagine: imagine, choose: randomMove) { table, seat, view in
                    #expect(view.income(0) == table.income(seat.index))
                    #expect(view.prestige[0] == table.prestige[seat.index])
                    guard !table.isOver else { return }
                    for tile in table.terrain.indices { #expect((view.terrain[tile] == .unknown) == !table.seen[seat.index].contains(tile)) }
                }
            }
        }
    }

    /// Outra partida possível: o que há nas casas não descobertas, e o que os outros guardam, muda à vontade.
    private func imagine(_ state: NascenteState, _ seat: Seat, _ random: inout SeededGenerator) -> NascenteState {
        guard !state.isOver else { return state }
        var next = state
        let me = seat.index, seen = state.seen[me], hidden = state.terrain.indices.filter { !seen.contains($0) }
        for tile in hidden {
            next.terrain[tile] = random.element(of: [.field, .wood, .hill, .water])!
            next.goods[tile] = random.element(of: [.none, .fruit, .ore, .spring])!
            next.works[tile] = random.element(of: [nil, .farm, .mine])!
            (next.owner[tile], next.home[tile]) = (-1, -1)
            if random.chance(1, in: 2) { next.roads.insert(tile) }
        }
        for other in state.seats where other != me {
            next.food[other] = random.int(below: 40)
            next.skills[other] = UInt16(random.int(below: 4096))
            next.lessons[other] = random.int(below: 3)
            for _ in 0..<20 { next.seen[other].insert(random.int(below: state.grid.count)) }
        }
        next.villages.removeAll { !seen.contains($0.tile) }
        next.troops.removeAll { !seen.contains($0.tile) }
        for tile in hidden.prefix(3) { next.troops.append(Troop(tile: tile, owner: (me + 1) % state.options.players, kind: .rider, home: tile)) }
        next.troops.sort { $0.tile < $1.tile }
        for index in next.troops.indices where next.troops[index].owner != me { next.troops[index].home = random.int(below: state.grid.count) }
        // A casa que se vê, de uma vila que não se vê, pode ser de outra vila do mesmo povo.
        for tile in next.home.indices where next.home[tile] >= 0 && !seen.contains(Int(next.home[tile])) { next.home[tile] = Int16(hidden.last!) }
        next.news.append(News(event: .founded((me + 1) % state.options.players, at: hidden.first ?? 0), round: state.round, witnesses: ~(1 << UInt8(me))))
        return next
    }

    @Test func otherPeoplesMovesStayHidden() {
        let a = 14 * 4 + 4
        let state = field([troop(.spear, a)]) { $0.seen[1] = TileSet(); $0.seen[1].insert(a) }
        func shown(_ move: NascenteMove) -> NascenteMove { Rules.shownMove(move, by: Seat(0), to: Seat(1), in: state) }
        #expect(shown(.step(from: a, to: a + 1)) == .unseen && shown(.study(.roads)) == .unseen && shown(.recruit(.spear, at: 0)) == .unseen)
        #expect(shown(.found(a)) == .found(a) && shown(.endTurn) == .endTurn)
        #expect(Rules.applying(.unseen, to: state) == nil)
    }
}
