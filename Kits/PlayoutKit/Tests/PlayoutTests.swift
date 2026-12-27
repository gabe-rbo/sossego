import PlayoutKit
import SuiteCore
import Testing

/// Cada lugar tira de um a três palitos; quem tira o último perde. `luck` é um monte escondido que não importa.
private struct Sticks: PlayoutGame {
    var left: Int
    var turn = 0
    var hidden = 0

    var mover: Int? { left > 0 ? turn : nil }
    mutating func imagine(_ dice: inout PlayoutDice) { hidden = dice.int(below: 5) }
    func forEachMove(_ body: (Int, Float) -> Void) { for take in 1...min(3, left) { body(take, 1) } }

    mutating func play(_ move: Int, _: inout PlayoutDice) {
        left -= move
        turn = 1 - turn
    }

    mutating func finish(_ dice: inout PlayoutDice) -> Values {
        while left > 0 { play(1 + dice.int(below: min(3, left)), &dice) }
        // Quem jogou por último perdeu, e a vez já passou para o outro.
        var values = Values(repeating: 0)
        values[turn] = 1
        return values
    }
}

@Suite struct PlayoutTests {
    @Test(arguments: [6, 7, 8, 10, 11, 12])
    func findsTheWinningMove(_ sticks: Int) throws {
        // Ganha quem deixa um a mais que um múltiplo de quatro.
        var random = SeededGenerator(seed: 1)
        let results = try PlayoutSearch.vote(
            root: Sticks(left: sticks), settings: .init(playouts: 3000), trees: 2, limit: .seconds(20), random: &random,
            order: <)
        #expect(results.first?.move == (sticks - 1) % 4)
        #expect(results.reduce(0) { $0 + $1.visits } == 6000)
    }

    @Test func sameSeedSameAnswer() throws {
        let runs = try (0..<2).map { _ in
            var random = SeededGenerator(seed: 9)
            return try PlayoutSearch.vote(
                root: Sticks(left: 9), settings: .init(playouts: 300), trees: 3, limit: .seconds(20), random: &random,
                order: <
            ).map(\.visits)
        }
        #expect(runs[0] == runs[1])
    }

    @Test func diceStayInRange() {
        var dice = PlayoutDice(seed: 0)
        var counts = [Int](repeating: 0, count: 6)
        for _ in 0..<6000 {
            counts[dice.int(below: 6)] += 1
            let unit = dice.unit()
            #expect(unit >= 0 && unit < 1)
        }
        #expect(counts.allSatisfy { $0 > 800 && $0 < 1200 })
    }
}
