import ArcadeKit
import SnakeRules
import SuiteCore
import Testing

private typealias Rules = SnakeRules

/// Uma partida já andando, com a comida onde o teste quiser.
private func running(_ options: SnakeOptions = SnakeOptions(), food: GridPoint? = nil, seed: UInt64 = 1) -> SnakeState {
    var state = Rules.newGame(options: options, seed: seed)
    state.countdown = 0
    state.food = food
    return state
}

/// Avança até a cobra andar uma casa.
private func step(_ state: inout SnakeState, _ times: Int = 1) {
    for _ in 0..<(times * state.interval) { Rules.tick(&state) }
}

@Suite struct SnakeTests {
    @Test func seedIsStableForever() {
        let state = Rules.newGame(options: SnakeOptions(), seed: 7)
        #expect(state.body == [GridPoint(7, 7), GridPoint(7, 6), GridPoint(7, 5)])
        #expect(state.food == Rules.newGame(options: SnakeOptions(), seed: 7).food)
        #expect(state.food != nil && !state.body.contains(state.food!))
    }

    @Test func waitsForTheCountdownOrTheFirstArrow() {
        var state = Rules.newGame(options: SnakeOptions(), seed: 1)
        let start = state.head
        for _ in 0..<100 { Rules.tick(&state) }
        #expect(state.head == start)
        let turned = Rules.apply(.turn(.up), to: &state)
        Rules.tick(&state)
        #expect(turned && state.head == start.moved(.up))
    }

    @Test func pointingAheadAlsoStarts() {
        var state = Rules.newGame(options: SnakeOptions(), seed: 1)
        let accepted = Rules.apply(.turn(.right), to: &state)
        #expect(accepted && state.countdown == 0 && state.queued.isEmpty)
    }

    @Test func turnsAreQueuedAndNeverReverse() {
        var state = running()
        let results = [GridDirection.left, .up, .down, .left, .down, .right].map { Rules.apply(.turn($0), to: &state) }
        // Volta direta e repetição são recusadas; a fila guarda três curvas.
        #expect(results == [false, true, false, true, true, false])
        #expect(state.queued == [.up, .left, .down])
        let start = state.head
        step(&state, 2)
        #expect(state.head == start.moved(.up).moved(.left))
    }

    @Test func eatingGrowsAndScores() {
        var state = running()
        state.food = state.head.moved(.right)
        step(&state)
        #expect(state.score == 1 && state.food != nil && state.body.count == 3)
        state.food = nil
        step(&state)
        #expect(state.body.count == 4)
    }

    @Test func speedsUpOnlyWhenAsked() {
        for accelerates in [true, false] {
            var state = running(SnakeOptions(field: .large, accelerates: accelerates))
            for _ in 0..<5 {
                state.food = state.head.moved(.right)
                step(&state)
            }
            #expect(state.interval == (accelerates ? 7 : 8))
        }
    }

    @Test func wallsKillAndWrappingDoesNot() {
        var walled = running()
        step(&walled, walled.size.columns)
        #expect(Rules.status(of: walled) == .finished(.lost))

        var open = running(SnakeOptions(wraps: true))
        let start = open.head
        step(&open, open.size.columns)
        #expect(Rules.status(of: open) == .playing && open.head == start)
    }

    @Test func theTailCellIsFreeUnlessGrowing() {
        // Um laço de 2 por 2: a cabeça entra onde a cauda estava.
        let loop = [GridPoint(5, 5), GridPoint(6, 5), GridPoint(6, 6), GridPoint(5, 6)]
        var state = running()
        state.body = loop
        state.heading = .up
        _ = Rules.apply(.turn(.right), to: &state)
        var growing = state
        growing.growth = 1
        step(&state)
        step(&growing)
        #expect(state.end == nil && state.head == GridPoint(5, 6))
        #expect(growing.end == .crashed)
    }

    @Test func bonusAppearsCountsMoreAndExpires() {
        var state = running()
        state.bonus = .init(point: state.head.moved(.right), ticksLeft: 60)
        step(&state)
        #expect(state.score == 5 && state.bonus == nil)
        state.bonus = .init(point: GridPoint(0, 0), ticksLeft: 3)
        for _ in 0..<3 { Rules.tick(&state) }
        #expect(state.bonus == nil)
    }

    @Test func fillingTheFieldWins() {
        var state = running(SnakeOptions(field: .small))
        // Um caminho em zigue-zague cobre o campo todo, menos a casa da fruta.
        var path: [GridPoint] = []
        for row in 0..<state.size.rows {
            let columns = Array(0..<state.size.columns)
            path += (row.isMultiple(of: 2) ? columns : columns.reversed()).map { GridPoint(row, $0) }
        }
        state.body = path.dropLast().reversed()
        state.heading = .right
        state.food = path.last
        state.growth = 1
        step(&state)
        #expect(Rules.status(of: state) == .finished(.solved))
    }

    @Test func clicksSteerSideways() {
        let state = running()
        #expect(state.turn(toward: GridPoint(0, 0)) == .up)
        #expect(state.turn(toward: GridPoint(14, 20)) == .down)
        #expect(state.turn(toward: GridPoint(state.head.row, 0)) == nil)
    }

    @Test(arguments: [UInt64(1), 2, 3, 4, 5, 6, 7, 8])
    func sameInputsSameGame(seed: UInt64) throws {
        let options = SnakeOptions(speed: .frantic, wraps: true)
        try checkRealtime(Rules.self, options: options, seed: seed, ticks: 1_200, input: { _, random in
            random.chance(1, in: 20) ? .turn(random.element(of: GridDirection.allCases)!) : nil
        }, invariant: { state in
            #expect(Set(state.body).count == state.body.count || state.end != nil)
            #expect(state.body.allSatisfy(state.size.contains))
            if let food = state.food { #expect(!state.body.contains(food)) }
        })
    }
}
