@testable import FuxicoRules
import PlayoutKit
import SuiteCore
import SuiteTestSupport
import Testing

private func moves(_ state: FuxicoState) -> [FuxicoRules.Move] {
    var all: [FuxicoRules.Move] = []
    FuxicoPosition(table: state.table, taste: .init(), roundsAhead: 0).forEachMove { move, _ in all.append(move) }
    return all
}

@Suite struct RulesTests {
    @Test func quiltIsALatinSquare() {
        for index in 0..<5 {
            #expect(Set((0..<5).map { FuxicoTable.color(row: index, column: $0) }).count == 5)
            #expect(Set((0..<5).map { FuxicoTable.color(row: $0, column: index) }).count == 5)
            for color in 0..<5 {
                #expect(FuxicoTable.color(row: index, column: FuxicoTable.column(color, row: index)) == color)
            }
        }
    }

    @Test func followsTheContract() throws {
        for seed in 0..<9 as Range<UInt64> {
            let options = FuxicoRules.Options(players: 2 + Int(seed % 3), goal: 1 + Int(seed / 3 % 2))
            try checkRules(
                FuxicoRules.self, options: options, seed: seed, maxMoves: 1200,
                choose: { state, random in random.element(of: moves(state)) },
                invariant: { state in
                    #expect(state.table.total == 100)
                    #expect((0..<options.players).allSatisfy { state.table.score($0) >= 0 })
                    #expect(state.table.isOver || !state.table.isRoundOver)
                    // As jogadas geradas são exatamente as que a regra aceita.
                    guard !state.table.isOver, state.table.round == 2 else { return }
                    var legal = 0
                    for basket in -1...state.table.basketCount + 1 {
                        for color in -1...5 {
                            for row in -1...6 where state.canPlay(.init(basket: basket, color: color, row: row)) { legal += 1 }
                        }
                    }
                    #expect(legal == moves(state).count)
                })
        }
        #expect(throws: FuxicoRules.InvalidOptions.self) { try FuxicoRules.newGame(options: .init(players: 5), seed: 1) }
    }

    @Test func leftoversGoToTheCenterAndTheThimbleCosts() throws {
        let state = try FuxicoRules.newGame(options: .init(), seed: 4)
        let color = try #require((0..<5).first { state.table.count(0, $0) > 0 })
        let count = state.table.count(0, color), seat = state.table.turn
        let next = try #require(FuxicoRules.applying(.init(basket: 0, color: color, row: 0), to: state))
        #expect((0..<5).allSatisfy { next.table.count(0, $0) == 0 })
        #expect((0..<5).reduce(0) { $0 + next.table.count(next.table.center, $1) } == 4 - count)
        // A primeira linha só tem um lugar.
        #expect(next.table.lineCount(seat, 0) == 1 && next.table.floorItems(seat) == Array(repeating: color, count: count - 1))
        #expect(next.table.hasThimble && next.table.turn == 1 - seat)
        guard let other = (0..<5).first(where: { next.table.count(next.table.center, $0) > 0 }) else { return }
        let after = try #require(FuxicoRules.applying(
            .init(basket: next.table.center, color: other, row: FuxicoRules.Move.floor), to: next))
        #expect(after.table.floorItems(1 - seat).first == FuxicoTable.thimble && !after.table.hasThimble)
        #expect(after.table.starter == 1 - seat && after.lastTaken?.tookThimble == true)
    }

    /// Conta os pontos de uma colcha montada à mão.
    @Test func scoring() {
        var table = FuxicoTable(players: 2, goal: 1)
        table.sewForTest(0, [(0, 0), (0, 1), (1, 2), (2, 2)])
        // Sozinho vale 1; junto, a fileira e a coluna somam.
        #expect(table.worth(0, 4, 4) == 1)
        #expect(table.worth(0, 0, 2) == 3 + 3)
        #expect(table.worth(0, 1, 1) == 2 + 2)
        #expect(table.worth(0, 2, 3) == 2)
        table.sewForTest(0, [(0, 2), (0, 3), (0, 4), (3, 2), (4, 2)])
        #expect(table.fullRows(0) == 1 && table.fullColumns(0) == 1 && table.fullColors(0) == 0)
        table.sew()
        #expect(table.isOver && table.score(0) == FuxicoTable.rowBonus + FuxicoTable.columnBonus && table.score(1) == 0)
    }

    @Test func onlyTheDealIsHidden() throws {
        // Quem joga não recebe o gerador: a observação é a mesa, e nela o saco só tem contagens.
        var state = try FuxicoRules.newGame(options: .init(), seed: 8)
        var random = SeededGenerator(seed: 1), rounds = 0
        while !state.table.isOver {
            let pick = random.element(of: moves(state))
            let move = try #require(pick)
            let next = try #require(FuxicoRules.applying(move, to: state))
            let isNewRound = next.table.round != state.table.round
            #expect(FuxicoRules.reveals(move, from: state, to: next) == isNewRound)
            if isNewRound { rounds += 1 }
            state = next
        }
        #expect(rounds >= 4)
    }
}
