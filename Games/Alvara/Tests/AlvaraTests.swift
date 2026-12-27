import ArcadeKit
import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import AlvaraRules

private func at(_ x: Int, _ y: Int) -> Int { Land.cell(x, y)! }

/// Um terreno liso e com dinheiro, para medir uma coisa de cada vez.
private func field(money: Int = 1_000_000, milestone: Int = 4, challenge: Challenge = .normal, canFail: Bool = false) throws -> AlvaraState {
    var state = AlvaraState(options: .init(challenge: challenge, canFail: canFail), ground: Array(repeating: .plain, count: Land.count), random: SeededGenerator(seed: 1))
    (state.money, state.milestone) = (money, milestone)
    return state
}

private func build(_ block: Block, _ cells: [Int], in state: inout AlvaraState) {
    #expect(AlvaraRules.apply(.build(block, cells), to: &state), "\(block)")
}

private func row(_ y: Int, _ xs: ClosedRange<Int>) -> [Int] { xs.map { at($0, y) } }

private func live(_ state: inout AlvaraState, days: Int) {
    for _ in 0..<days * AlvaraState.ticksPerDay { AlvaraRules.tick(&state) }
}

/// Uma rua com casas de um lado, oficinas longe, luz e água.
private func village(_ state: inout AlvaraState) {
    build(.street, row(10, 2...40), in: &state)
    build(.homes, row(9, 2...18) + row(11, 2...18), in: &state)
    build(.shops, row(9, 19...23), in: &state)
    build(.works, row(9, 32...40) + row(11, 32...40), in: &state)
    build(.coal, [at(30, 9)], in: &state)
    build(.tower, [at(29, 9), at(29, 11)], in: &state)
}

@Test func mapsAreStableAndHaveRoom() throws {
    for terrain in Terrain.allCases {
        for seed in 1...20 as ClosedRange<UInt64> {
            let state = try AlvaraRules.newGame(options: .init(terrain: terrain), seed: seed)
            #expect(state.ground.count { $0 != .water } > 600)
            #expect(try AlvaraRules.newGame(options: .init(terrain: terrain), seed: seed) == state)
            #expect(state.goals == state.goals.sorted())
        }
    }
}

@Test func aVillageGrowsFromNothing() throws {
    var state = try field()
    village(&state)
    #expect(state.survey.population == 0)
    live(&state, days: 120)
    #expect(state.survey.population >= 200)
    #expect(state.survey.shopJobs > 0 && state.survey.workJobs > 0)
}

@Test func everyLotSaysWhyItDoesNotGrow() throws {
    var state = try field()
    build(.homes, [at(5, 5)], in: &state)
    #expect(state.survey.blocker(at(5, 5), in: state) == .noRoad)
    build(.street, row(7, 2...20), in: &state)
    #expect(state.survey.blocker(at(5, 5), in: state) == .noPower)
    build(.coal, [at(20, 6)], in: &state)
    #expect(state.survey.blocker(at(5, 5), in: state) == .noWater)
    build(.tower, [at(19, 6)], in: &state)
    #expect(state.survey.blocker(at(5, 5), in: state) == nil)
    state.levels[at(5, 5)] = 1
    state.survey = Survey(of: state)
    #expect(state.survey.blocker(at(5, 5), in: state) == .lowValue(needs: 50))
    build(.park, [at(4, 5), at(6, 5)], in: &state)
    #expect(state.survey.blocker(at(5, 5), in: state) == .noSchool)
    build(.school, [at(8, 6)], in: &state)
    #expect(state.survey.blocker(at(5, 5), in: state) == nil)
}

/// Um lote só sobe quando a explicação diz que nada o impede.
@Test func growthNeverContradictsTheExplanation() throws {
    var state = try field()
    village(&state)
    build(.park, row(8, 4...8), in: &state)
    build(.school, [at(12, 8)], in: &state)
    build(.avenue, row(10, 28...40), in: &state)
    for _ in 0..<300 {
        let before = state
        live(&state, days: 1)
        for cell in 0..<Land.count where state.levels[cell] > before.levels[cell] {
            #expect(before.survey.blocker(cell, in: before) == nil)
            #expect(state.levels[cell] == before.levels[cell] + 1)
        }
    }
}

@Test func powerRunsOutFarFromThePlant() throws {
    var state = try field()
    build(.street, row(10, 0...47), in: &state)
    build(.solar, [at(0, 9)], in: &state)
    build(.tower, [at(1, 9), at(1, 11)], in: &state)
    build(.homes, row(9, 2...47) + row(11, 2...47), in: &state)
    for cell in state.blocks.indices where state.blocks[cell] == .homes { state.levels[cell] = 1 }
    state.survey = Survey(of: state)
    let lit = row(9, 2...47).map { state.survey.hasPower[$0] }
    #expect(lit.first == true && lit.last == false)
    // Uma vez que acaba, não volta mais adiante.
    #expect(lit == lit.sorted { $0 && !$1 })
    #expect(state.survey.power.used == 92 && state.survey.power.made == 70)
    #expect(state.survey.hasPower.count { $0 } == 70)
}

@Test func separateRoadsDoNotShareWater() throws {
    var state = try field()
    build(.street, row(5, 2...10), in: &state)
    build(.street, row(15, 2...10), in: &state)
    build(.tower, [at(5, 4)], in: &state)
    build(.homes, [at(7, 4), at(7, 14)], in: &state)
    #expect(state.survey.hasWater[at(7, 4)] && !state.survey.hasWater[at(7, 14)])
    build(.street, (6...14).map { at(10, $0) }, in: &state)
    #expect(state.survey.hasWater[at(7, 14)])
}

/// Quem sai de casa passa por todas as ruas até o trabalho mais perto.
@Test func commutersAddUpOnTheWayToWork() throws {
    var state = try field()
    build(.street, row(10, 2...30), in: &state)
    build(.homes, row(9, 2...11), in: &state)
    build(.works, [at(30, 9)], in: &state)
    for cell in row(9, 2...11) { state.levels[cell] = 3 }
    state.levels[at(30, 9)] = 1
    state.survey = Survey(of: state)
    #expect(state.survey.traffic[at(20, 10)] == 10 * 30 * 100 / 250)
    build(.avenue, row(10, 2...30), in: &state)
    #expect(state.survey.traffic[at(20, 10)] == 10 * 30 * 100 / 900)
}

@Test func worksAreCheckedBeforeTheyArePaid() throws {
    var state = try field(money: 100, milestone: 0)
    let before = state
    #expect(!AlvaraRules.apply(.build(.street, row(3, 0...9)), to: &state))
    #expect(!AlvaraRules.apply(.build(.school, [at(3, 3)]), to: &state))
    #expect(!AlvaraRules.apply(.build(.street, [at(3, 3), at(3, 3)]), to: &state))
    #expect(!AlvaraRules.apply(.build(.street, [-1]), to: &state))
    #expect(!AlvaraRules.apply(.setTax(21), to: &state))
    #expect(state == before)
    build(.street, row(3, 0...4), in: &state)
    #expect(state.money == 0)
}

@Test func undoGivesEverythingBack() throws {
    var state = try AlvaraRules.newGame(options: .init(terrain: .hills), seed: 4)
    let before = state, woods = state.ground.indices.filter { state.ground[$0] == .woods }.prefix(6)
    build(.street, Array(woods), in: &state)
    #expect(state.ground[woods.first!] == .plain)
    #expect(AlvaraRules.apply(.undo, to: &state))
    #expect(state.money == before.money && state.ground == before.ground && state.blocks == before.blocks && state.survey == before.survey)
    #expect(!AlvaraRules.apply(.undo, to: &state))
    build(.street, Array(woods), in: &state)
    live(&state, days: 8)
    #expect(!state.canUndo)
}

@Test func debtBringsTheStateIn() throws {
    var state = try field(money: 6000, milestone: 0)
    build(.coal, [at(3, 3), at(9, 9)], in: &state)
    state.money = 0
    live(&state, days: 30)
    #expect(state.interventions == 1 && state.money == 1500 && state.tax == 14)
    #expect(!AlvaraRules.apply(.setTax(5), to: &state))
    #expect(AlvaraRules.status(of: state) == .playing)

    var strict = try field(money: 6000, milestone: 0, canFail: true)
    build(.coal, [at(3, 3), at(9, 9)], in: &strict)
    strict.money = 0
    live(&strict, days: 30)
    #expect(AlvaraRules.status(of: strict) == .finished(.lost))
}

@Test func milestonesPayOnceAndRequestsFollow() throws {
    var state = try field(milestone: 0)
    village(&state)
    live(&state, days: 150)
    #expect(state.milestone >= 1)
    #expect(state.request != nil)
    #expect(AlvaraRules.apply(.refuseRequest, to: &state))
    #expect(!AlvaraRules.apply(.refuseRequest, to: &state))
}

@Test func aMetRequestPays() throws {
    var state = try field()
    build(.street, row(10, 2...10), in: &state)
    state.request = Request(kind: .parks, goal: 2, reward: 700)
    build(.park, [at(3, 9), at(4, 9)], in: &state)
    let money = state.money
    live(&state, days: 1)
    #expect(state.request == nil && state.requestsMet == 1 && state.money == money + 700)
}

@Test func theSaveKeepsTheTown() throws {
    var state = try field()
    village(&state)
    live(&state, days: 77)
    build(.park, [at(3, 8)], in: &state)
    var copy = try JSONDecoder().decode(AlvaraState.self, from: JSONEncoder().encode(state))
    #expect(copy == state)
    live(&state, days: 40)
    live(&copy, days: 40)
    #expect(copy == state)
}

/// Obras ao acaso em todos os terrenos: nada quebra, o dinheiro fecha e a vistoria é sempre a do estado.
@Test func randomMayorsNeverBreakTheTown() throws {
    var random = SeededGenerator(seed: 99)
    for terrain in Terrain.allCases {
        var state = try AlvaraRules.newGame(options: .init(terrain: terrain, challenge: .calm), seed: 8)
        (state.money, state.milestone) = (300_000, 4)
        for _ in 0..<400 {
            let block = random.element(of: Block.allCases)!, x = random.int(below: Land.width), y = random.int(below: Land.height)
            let cells = (0...random.int(below: 6)).compactMap { block.isRoad ? Land.cell(x + $0, y) : Land.cell(x + $0 % 3, y + $0 / 3) }
            let plan = AlvaraRules.plan(block, cells, in: state), money = state.money
            let done = AlvaraRules.apply(.build(block, cells), to: &state)
            #expect(done == (plan.problem == nil))
            #expect(state.money == (done ? money - plan.price : money))
            if random.chance(1, in: 9) { _ = AlvaraRules.apply(.undo, to: &state) }
            if random.chance(1, in: 9) { _ = AlvaraRules.apply(.setTax(random.int(below: 21)), to: &state) }
            live(&state, days: random.int(below: 3))
            #expect(state.survey == Survey(of: state))
            #expect(state.levels.indices.allSatisfy { state.blocks[$0].isZone || state.levels[$0] == 0 })
        }
    }
}
