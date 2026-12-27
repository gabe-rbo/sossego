import DobraRules
import Foundation
import SuiteCore
import SuiteTestSupport
import Testing

/// Referência independente: empurra as peças de uma linha casa por casa em direção ao começo, como fariam na
/// mesa. Uma peça que acabou de se juntar não se junta de novo.
private func reference(_ line: [Int]) -> (line: [Int], points: Int) {
    var cells = line, merged = line.map { _ in false }, points = 0
    for start in cells.indices where cells[start] != 0 {
        var i = start
        while i > 0 && cells[i - 1] == 0 {
            cells.swapAt(i, i - 1)
            i -= 1
        }
        if i > 0 && cells[i - 1] == cells[i] && !merged[i - 1] {
            cells[i - 1] += 1
            cells[i] = 0
            merged[i - 1] = true
            points += 1 << cells[i - 1]
        }
    }
    return (cells, points)
}

/// Lê o tabuleiro virado de modo que a direção aponte para o começo de cada linha.
private func lines(_ exponents: [Int], side: Int, toward direction: GridDirection) -> [[Int]] {
    (0..<side).map { k in
        (0..<side).map { step in
            switch direction {
            case .left: exponents[k * side + step]
            case .right: exponents[k * side + (side - 1 - step)]
            case .up: exponents[step * side + k]
            case .down: exponents[(side - 1 - step) * side + k]
            }
        }
    }
}

private func value(_ exponent: Int) -> Int { exponent == 0 ? 0 : 1 << exponent }

@Suite struct DobraRulesTests {
    /// Cada jogada, em tabuleiros ao acaso, contra a referência: só a peça nova pode diferir.
    @Test func slidesMatchTheReference() throws {
        var random = SeededGenerator(seed: 1)
        var moved = 0, blocked = 0
        for _ in 0..<6000 {
            let side = 3 + random.int(below: 3)
            let exponents = (0..<side * side).map { _ in random.chance(1, in: 3) ? 0 : 1 + random.int(below: 3) }
            let state = try #require(DobraState(side: side, exponents: exponents))
            for direction in GridDirection.allCases {
                let expected = lines(exponents, side: side, toward: direction).map(reference)
                let changes = expected.map(\.line) != lines(exponents, side: side, toward: direction)
                guard let next = DobraRules.applying(direction, to: state) else {
                    #expect(!changes, "\(exponents) \(direction)")
                    blocked += 1
                    continue
                }
                #expect(changes, "\(exponents) \(direction)")
                moved += 1
                #expect(next.score == expected.reduce(0) { $0 + $1.points })
                let got = lines(next.exponents, side: side, toward: direction)
                let spawned = zip(got.joined(), expected.map(\.line).joined()).filter { $0 != $1 }
                #expect(spawned.count == 1, "uma peça nova e nada mais: \(exponents) \(direction)")
                #expect(spawned.allSatisfy { $0.1 == 0 && ($0.0 == 1 || $0.0 == 2) })
            }
        }
        #expect(moved > 1000 && blocked > 100, "\(moved) \(blocked)")
    }

    @Test(arguments: [
        ([1, 1, 1, 1], [2, 2, 0, 0]),
        ([2, 1, 1, 0], [2, 2, 0, 0]),
        ([1, 0, 0, 1], [2, 0, 0, 0]),
        ([2, 2, 2, 0], [3, 2, 0, 0]),
        ([3, 2, 1, 1], [3, 2, 2, 0]),
    ])
    func eachTileMergesOnce(before: [Int], after: [Int]) throws {
        let state = try #require(DobraState(side: 4, exponents: before + Array(repeating: 0, count: 12)))
        let next = try #require(DobraRules.applying(.left, to: state))
        let first = Array(next.exponents.prefix(4))
        // A peça nova pode cair na primeira linha, em uma casa que ficou vazia.
        #expect(zip(first, after).allSatisfy { $0 == $1 || $1 == 0 })
    }

    @Test func followsTheContract() throws {
        for seed in UInt64(0)..<20 {
            let options = DobraOptions(side: DobraOptions.sides[Int(seed % 3)])
            var sum: Int?
            try checkRules(DobraRules.self, options: options, seed: seed, maxMoves: 150, choose: { state, random in
                random.element(of: GridDirection.allCases.filter { DobraRules.applying($0, to: state) != nil })
            }, invariant: { state in
                // Juntar não muda a soma; ela só cresce com a peça que nasce.
                let now = state.exponents.reduce(0) { $0 + value($1) }
                if let sum { #expect(now - sum == 2 || now - sum == 4) }
                sum = now
                #expect(Set(state.cells.compactMap { $0?.id }).count == state.cells.compactMap { $0 }.count)
            })
        }
    }

    @Test func newGameHasTwoTiles() throws {
        for side in DobraOptions.sides {
            let state = try DobraRules.newGame(options: .init(side: side), seed: 9)
            #expect(state.cells.compactMap { $0 }.count == 2)
            #expect(state.score == 0)
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no sorteio for proposital, e aumente `rulesVersion`.
    @Test func seedIsStableForever() throws {
        var state = try DobraRules.newGame(options: .init(), seed: 42)
        for direction in [GridDirection.left, .up, .right, .down, .left] {
            state = DobraRules.applying(direction, to: state) ?? state
        }
        #expect(state.exponents == [0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 3, 1, 0, 0])
    }

    @Test func endsOnlyWhenStuck() throws {
        let stuck = [1, 2, 1, 2, 1, 2, 1, 2, 1]
        let lost = try #require(DobraState(side: 3, exponents: stuck, goal: 7))
        #expect(DobraRules.status(of: lost) == .finished(.lost))
        #expect(GridDirection.allCases.allSatisfy { DobraRules.applying($0, to: lost) == nil })
        let won = try #require(DobraState(side: 3, exponents: [7] + stuck.dropFirst(), goal: 7))
        #expect(DobraRules.status(of: won) == .finished(.solved))
        // Com a meta atingida mas ainda com jogada, a partida continua.
        let going = try #require(DobraState(side: 3, exponents: [7, 0, 0, 0, 0, 0, 0, 0, 0], goal: 7))
        #expect(going.hasReachedGoal && DobraRules.status(of: going) == .playing)
        // Cheio, mas com duas iguais lado a lado.
        let merge = try #require(DobraState(side: 3, exponents: [1, 1, 3, 2, 3, 2, 3, 2, 3]))
        #expect(DobraRules.status(of: merge) == .playing)
    }

    /// Toda meta cabe no tabuleiro: com n casas e peças 4 nascendo, a maior possível é 2 elevado a n + 1.
    @Test func everyGoalFits() {
        for side in DobraOptions.sides {
            for difficulty in DobraDifficulty.allCases {
                #expect(DobraOptions(side: side, difficulty: difficulty).goalExponent < side * side + 1)
            }
        }
    }

    @Test func refusesCorruptedSaves() throws {
        let state = try DobraRules.newGame(options: .init(), seed: 3)
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(DobraState.self, from: data) == state)
        let json = String(decoding: data, as: UTF8.self)
        let broken = json.replacingOccurrences(of: "\"side\":4", with: "\"side\":3")
        #expect(broken != json)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(DobraState.self, from: Data(broken.utf8)) }
    }
}
