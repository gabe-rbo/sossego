import SuiteCore
import SuiteTestSupport
import Testing
@testable import VeredasRules

@Suite struct VeredasRoomTests {
    @Test(arguments: 2...5, [false, true]) func theOrderOfTheBagStaysOnTheTable(players: Int, isComplete: Bool) throws {
        try checkRoom(
            VeredasRules.self, options: .init(
                players: players, opponent: .person, length: .short,
                hasRiver: isComplete, hasHummingbird: isComplete, hasExtraWoods: isComplete), seed: UInt64(players),
            rotates: false,
            imagine: { state, _, random in
                var other = state
                other.bag = random.shuffled(state.bag)
                return other
            },
            choose: anyMove,
            inspect: { table, seat, view in
                #expect(view.personSeat == seat.index && view.remainingByKind == table.remainingByKind)
            })
    }
}
