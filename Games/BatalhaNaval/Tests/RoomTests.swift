import SuiteCore
import SuiteTestSupport
import Testing
@testable import BatalhaNavalRules

@Suite struct BatalhaNavalRoomTests {
    static let tables: [BatalhaNavalOptions] = BatalhaNavalOptions.Shots.allCases.flatMap { shots in
        BatalhaNavalOptions.Fleet.allCases.flatMap { fleet in
            [true, false].map { .init(fleet: fleet, shots: shots, allowsTouching: !$0, announcesSunk: $0) }
        }
    }

    @Test(arguments: tables) func theHiddenFleetStaysOnTheTable(options: BatalhaNavalOptions) throws {
        try checkRoom(
            BatalhaNavalRules.self, options: options, seed: 5, rotates: true, maxMoves: 260,
            imagine: { state, seat, random in
                var other = state
                other.random = SeededGenerator(seed: random.next())
                let side = 1 - seat.index
                // Outra frota só é possível enquanto nenhum tiro disse nada dela.
                if state.seas[side].shots.isEmpty {
                    other.seas[side].ships = options.harbor.randomFleet(options.fleet.lengths, &random)
                }
                return other
            },
            choose: { state, random in
                guard state.isPlacing else {
                    return random.element(of: size.points.filter(state.canFire)).map(BatalhaNavalRules.Move.fire)
                }
                let index = random.int(below: state.seas[0].ships.count), old = state.seas[0].ships[index]
                let ships = options.harbor.randomFleet(options.fleet.lengths, &random)
                if let ship = ships.first(where: { $0.length == old.length && $0 != old && state.canPlace(index, $0) }) {
                    return .place(index, ship)
                }
                return random.int(below: 4) == 0 ? .start : .shuffle
            },
            inspect: { table, seat, view in
                let other = table.seas[1 - seat.index]
                #expect(view.seas[0].ships == table.seas[seat.index].ships)
                #expect(view.marks(on: 1) == table.marks(on: 1 - seat.index))
                #expect(view.knownAfloat(on: 1) == table.knownAfloat(on: 1 - seat.index))
                if table.winner == nil {
                    // Nenhum navio que ainda não afundou, nem seu tamanho além do que se avisa.
                    #expect(view.seas[1].ships == (options.announcesSunk ? other.ships.filter(other.isSunk) : []))
                } else {
                    #expect(view.seas[1].ships == other.ships)
                }
            })
    }

    private let size = BatalhaNavalRules.size

    @Test func theOtherFleetIsMasked() throws {
        let state = try BatalhaNavalRules.newGame(options: .init(), seed: 1)
        let move = BatalhaNavalRules.Move.place(0, state.seas[0].ships[0])
        #expect(BatalhaNavalRules.shownMove(move, by: Seat(0), to: Seat(1), in: state) == .shuffleOther)
        let other = BatalhaNavalRules.tableMove(move, from: Seat(1), in: state)
        #expect(BatalhaNavalRules.shownMove(other, by: Seat(1), to: Seat(0), in: state) == .shuffleOther)
        #expect(BatalhaNavalRules.shownMove(other, by: Seat(1), to: Seat(1), in: state) == move)
    }
}
