@testable import BatalhaNavalRules
import SuiteCore
import SuiteTestSupport
import Testing

@Suite struct RulesTests {
    static let variants: [BatalhaNavalOptions] = BatalhaNavalOptions.Fleet.allCases.flatMap { fleet in
        BatalhaNavalOptions.Shots.allCases.flatMap { shots in
            [true, false].map { BatalhaNavalOptions(fleet: fleet, shots: shots, allowsTouching: $0, announcesSunk: !$0) }
        }
    }

    @Test(arguments: variants)
    func followsTheContract(_ options: BatalhaNavalOptions) throws {
        for seed in 0..<3 as Range<UInt64> {
            let match = try checkRules(
                BatalhaNavalRules.self, options: options, seed: seed, maxMoves: 400,
                choose: { state, random in
                    if state.isPlacing { return random.chance(1, in: 3) ? .start : .shuffle }
                    return random.element(of: BatalhaNavalRules.size.points.filter(state.canFire)).map { .fire($0) }
                },
                invariant: { state in
                    for sea in state.seas {
                        #expect(sea.ships.map(\.length) == options.fleet.lengths)
                        #expect(options.harbor.isValid(sea.ships))
                        #expect(Set(sea.shots).count == sea.shots.count)
                    }
                    #expect(state.winner != nil || state.shotsLeft > 0)
                })
            #expect(match.status.isFinished)
        }
    }

    /// Confere a distância entre os navios casa por casa, sem os conjuntos de bits.
    @Test(arguments: BatalhaNavalOptions.Fleet.allCases, [true, false])
    func fleetsRespectTheDistance(_ fleet: BatalhaNavalOptions.Fleet, _ touching: Bool) throws {
        var hasTouched = false
        for seed in 0..<100 as Range<UInt64> {
            let state = try BatalhaNavalRules.newGame(options: .init(fleet: fleet, allowsTouching: touching), seed: seed)
            for sea in state.seas {
                let all = sea.ships.flatMap(\.points)
                #expect(Set(all).count == all.count && all.allSatisfy(BatalhaNavalRules.size.contains))
                for (index, ship) in sea.ships.enumerated() {
                    for other in sea.ships.dropFirst(index + 1) {
                        let near = ship.points.contains { a in
                            other.points.contains { abs($0.row - a.row) <= 1 && abs($0.column - a.column) <= 1 }
                        }
                        if near { hasTouched = true }
                    }
                }
            }
        }
        #expect(hasTouched == touching)
    }

    @Test func placingShips() throws {
        let fleet = [Ship(bow: GridPoint(0, 0), length: 5, isHorizontal: true),
                     Ship(bow: GridPoint(2, 0), length: 4, isHorizontal: true),
                     Ship(bow: GridPoint(4, 0), length: 3, isHorizontal: true),
                     Ship(bow: GridPoint(6, 0), length: 3, isHorizontal: true),
                     Ship(bow: GridPoint(8, 0), length: 2, isHorizontal: true)]
        var state = try BatalhaNavalRules.newGame(options: .init(), seed: 1)
        #expect(!state.canFire(at: GridPoint(0, 0)), "ainda não começou")
        // Um de cada vez para o canto, passando por lugares livres.
        while state.seas[0].ships != fleet {
            let index = try #require(fleet.indices.first { state.seas[0].ships[$0] != fleet[$0] && state.canPlace($0, fleet[$0]) }
                ?? { state = BatalhaNavalRules.applying(.shuffle, to: state)!; return nil }() ?? fleet.indices.first)
            if let next = BatalhaNavalRules.applying(.place(index, fleet[index]), to: state) { state = next }
        }
        #expect(!state.canPlace(4, Ship(bow: GridPoint(8, 9), length: 2, isHorizontal: true)), "fora do mar")
        #expect(!state.canPlace(4, Ship(bow: GridPoint(7, 3), length: 2, isHorizontal: true)), "encostado")
        #expect(!state.canPlace(4, Ship(bow: GridPoint(8, 4), length: 3, isHorizontal: true)), "outro tamanho")
        #expect(state.canPlace(4, Ship(bow: GridPoint(8, 4), length: 2, isHorizontal: false)))
        state = try #require(BatalhaNavalRules.applying(.start, to: state))
        #expect(!state.canPlace(4, Ship(bow: GridPoint(8, 4), length: 2, isHorizontal: false)), "a batalha já começou")
    }

    /// Sortear de novo a própria frota não muda a do computador.
    @Test func shufflingKeepsTheOtherFleet() throws {
        let state = try BatalhaNavalRules.newGame(options: .init(), seed: 4)
        let next = try #require(BatalhaNavalRules.applying(.shuffle, to: state))
        #expect(next.seas[1] == state.seas[1] && next.seas[0] != state.seas[0])
    }

    @Test func shotsPerTurn() throws {
        let person = [Ship(bow: GridPoint(0, 0), length: 2, isHorizontal: true), Ship(bow: GridPoint(5, 0), length: 1, isHorizontal: true)]
        func battle(_ shots: BatalhaNavalOptions.Shots) -> BatalhaNavalState {
            BatalhaNavalState(options: .init(shots: shots), person: person, computer: person)
        }
        func fire(_ state: BatalhaNavalState, _ points: (Int, Int)...) throws -> BatalhaNavalState {
            try points.reduce(state) { state, point in
                try #require(BatalhaNavalRules.applying(.fire(GridPoint(point.0, point.1)), to: state))
            }
        }
        #expect(try fire(battle(.one), (0, 0)).turn == Seat(1))
        #expect(try fire(battle(.untilMiss), (0, 0)).turn == Seat(0))
        #expect(try fire(battle(.untilMiss), (0, 0), (9, 9)).turn == Seat(1))
        #expect(try fire(battle(.three), (0, 0), (9, 9)).turn == Seat(0))
        #expect(try fire(battle(.three), (0, 0), (9, 9), (9, 8)).turn == Seat(1))
        // Dois navios, dois tiros; o computador perdeu um e responde com um só.
        let salvo = try fire(battle(.perShip), (5, 0), (9, 9))
        #expect(salvo.turn == Seat(1) && salvo.shotsLeft == 1)
        #expect(BatalhaNavalRules.applying(.fire(GridPoint(0, 0)), to: try fire(battle(.untilMiss), (0, 0))) == nil)
        let won = try fire(battle(.untilMiss), (0, 0), (0, 1), (5, 0))
        #expect(won.winner == Seat(0))
    }

    /// O que se vê do mar adversário não entrega nada além dos tiros.
    @Test func marksShowOnlyWhatWasAnnounced() throws {
        let ships = [Ship(bow: GridPoint(0, 0), length: 2, isHorizontal: true), Ship(bow: GridPoint(5, 5), length: 3, isHorizontal: false)]
        for announces in [true, false] {
            var state = BatalhaNavalState(
                options: .init(shots: .untilMiss, announcesSunk: announces), person: ships, computer: ships)
            state = try #require(BatalhaNavalRules.applying(.fire(GridPoint(0, 0)), to: state))
            #expect(state.marks(on: 1)[0] == .hit && state.marks(on: 1)[1] == .unknown)
            state = try #require(BatalhaNavalRules.applying(.fire(GridPoint(0, 1)), to: state))
            #expect(state.marks(on: 1)[0] == (announces ? .sunk : .hit))
            #expect(state.knownAfloat(on: 1) == (announces ? [3] : [2, 3]))
            state = try #require(BatalhaNavalRules.applying(.fire(GridPoint(9, 9)), to: state))
            #expect(state.marks(on: 1).count { $0 == .unknown } == 97 && state.marks(on: 1)[99] == .miss)
        }
    }
}
