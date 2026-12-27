import SuiteCore
import SuiteTestSupport
import Testing
@testable import CanteiroRules

@Suite struct CanteiroRoomTests {
    @Test(arguments: CanteiroRules.Table.allCases) func eachPersonSeesTheirOwnSeat(table: CanteiroRules.Table) throws {
        try checkRoom(
            CanteiroRules.self, options: .init(table: table, opponent: .person), seed: 7, rotates: false,
            choose: { state, random in
                var spots: [CanteiroRules.Move] = []
                state.garden.forEachSpot(state.turn) { spots.append(CanteiroRules.Move($0)); return spots.count < 400 }
                return random.element(of: spots)
            },
            inspect: { _, seat, view in
                #expect(view.personSeat == seat.index && !view.computerSeats.contains(seat.index))
                #expect(view.computerSeats.count == table.seatCount - 1)
            })
    }
}
