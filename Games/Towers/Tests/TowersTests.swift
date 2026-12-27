import Foundation
import LatinKit
import SuiteCore
import SuiteTestSupport
import Testing
@testable import TowersRules

/// Referência lenta e independente: todas as grades possíveis, com as torres contadas de novo a cada uma.
private enum BruteForce {
    static func permutations(_ side: Int) -> [[Int]] {
        guard side > 0 else { return [[]] }
        return permutations(side - 1).flatMap { shorter in
            (0...shorter.count).map { Array(shorter[..<$0]) + [side] + Array(shorter[$0...]) }
        }
    }

    static func seen(_ heights: [Int]) -> Int {
        heights.indices.count { i in heights[..<i].allSatisfy { $0 < heights[i] } }
    }

    static func solutions(of board: TowersBoard) -> [[Int]] {
        let side = board.side
        func fits(_ line: [Int], _ first: TowersEdge, _ last: TowersEdge, _ position: Int) -> Bool {
            [(first, line), (last, line.reversed())].allSatisfy { edge, view in
                board.clues[edge.rawValue * side + position].map { $0 == seen(view) } ?? true
            }
        }
        let choices = (0..<side).map { row in
            permutations(side).filter { line in
                fits(line, .left, .right, row)
                    && (0..<side).allSatisfy { [0, line[$0]].contains(board.givens[row * side + $0]) }
            }
        }
        var found: [[Int]] = []
        func add(_ rows: [[Int]]) {
            guard rows.count < side else {
                if (0..<side).allSatisfy({ c in fits(rows.map { $0[c] }, .top, .bottom, c) }) { found.append(rows.flatMap(\.self)) }
                return
            }
            for line in choices[rows.count] where rows.allSatisfy({ zip($0, line).allSatisfy(!=) }) { add(rows + [line]) }
        }
        add([])
        return found
    }
}

private func randomBoard(_ random: inout SeededGenerator) -> TowersBoard {
    let side = 3 + random.int(below: 2)
    let square = randomLatinSquare(side: side, &random)
    let blank = TowersBoard(side: side, clues: Array(repeating: nil, count: side * 4))!
    let shown = 2 + random.int(below: 9)
    let clues = blank.clues.indices.map { index -> Int? in
        guard random.chance(shown, in: 12) else { return nil }
        if random.chance(1, in: 60) { return 1 + random.int(below: side) }
        return BruteForce.seen(blank.sightline(ofClue: index).map { square[$0] })
    }
    let givens = square.map { random.chance(1, in: 12) ? $0 : 0 }
    return TowersBoard(side: side, givens: givens, clues: clues)!
}

private let allOptions = TowersSize.allCases.flatMap { size in
    LatinDifficulty.allCases.map { TowersOptions(size: size, difficulty: $0) }
}

@Suite struct TowersSolverTests {
    @Test func skylineMatchesEveryOrder() {
        var random = SeededGenerator(seed: 1), impossible = 0
        for side in 1...6 {
            let orders = BruteForce.permutations(side)
            for _ in 0..<150 {
                let sets = (0..<side).map { _ in
                    (1...side).reduce(into: DigitSet()) { if random.chance(3, in: 4) { $0.insert(DigitSet($1)) } }
                }
                let visible = 1 + random.int(below: side)
                let good = orders.filter { order in
                    zip(sets, order).allSatisfy { $0.contains(DigitSet($1)) } && BruteForce.seen(order) == visible
                }
                let expected = (0..<side).map { i in good.reduce(into: DigitSet()) { $0.insert(DigitSet($1[i])) } }
                #expect(skylineSupport(sets, visible: visible) == (good.isEmpty ? nil : expected))
                if good.isEmpty { impossible += 1 }
            }
        }
        #expect(impossible > 50 && impossible < 700)
    }

    @Test func solutionCountsMatchTheReference() {
        var random = SeededGenerator(seed: 2), counts = [0, 0, 0]
        for _ in 0..<800 {
            let board = randomBoard(&random)
            let truth = BruteForce.solutions(of: board)
            counts[min(2, truth.count)] += 1
            let expected: LatinSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(LatinSolver.solutions(of: board.puzzle.0) == expected, "\(board.rows)")
            for step in LatinSolver.deduce(board.puzzle.0, upTo: .hard).steps {
                for change in step.changes {
                    #expect(truth.allSatisfy { change.digits.contains(DigitSet($0[change.cell])) }, "\(board.rows) \(step)")
                }
            }
        }
        print("Torres, 0/1/2+ soluções:", counts)
        #expect(counts.allSatisfy { $0 >= 40 })
    }
}

@Suite struct TowersGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: TowersOptions) throws {
        for seed in UInt64(0)..<5 {
            let state = try TowersRules.newGame(options: options, seed: seed)
            let puzzle = state.board.puzzle.0
            #expect(state.board.side == options.size.rawValue)
            #expect(state == TowersState(board: state.board), "a partida começa vazia")
            #expect(try TowersRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let solution) = LatinSolver.solutions(of: puzzle) else {
                Issue.record("sem solução única: \(state.board.rows)")
                continue
            }
            if options.size == .four { #expect(BruteForce.solutions(of: state.board) == [solution]) }
            #expect(TowersRules.status(of: TowersState(board: state.board, values: solution)!) == .finished(.solved))
            for difficulty in LatinDifficulty.allCases {
                let outcome = LatinSolver.deduce(puzzle, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(solution) : .stuck), "\(state.board.rows)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try TowersRules.newGame(options: TowersOptions(size: .five, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["....4..", "2......", "1.....3", ".......", "......1", ".......", ".3.4..."])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try TowersRules.newGame(options: TowersOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try TowersRules.newGame(options: TowersOptions(size: .seven, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `TOWERS_SAMPLES=100 scripts/jogos rules Towers generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["TOWERS_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var (clues, givens) = (0, 0)
            let times = try (0..<samples).map { seed in
                var board: TowersBoard?
                let time = try ContinuousClock().measure {
                    board = try TowersRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                clues += board!.clues.count { $0 != nil }
                givens += board!.givens.count { $0 != 0 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            print("Torres \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms,",
                  "p95 \(percentile(0.95)) ms, máx \(percentile(1)) ms, pistas \(clues / samples), alturas \(givens / samples)")
        }
    }
}

@Suite struct TowersRulesTests {
    @Test func followsTheRulesContract() throws {
        let state = try TowersRules.newGame(options: TowersOptions(size: .four), seed: 3)
        try checkRules(TowersRules.self, options: TowersOptions(size: .four), seed: 3, choose: { state, random in
            while true {
                let cell = random.int(below: 16), digit = 1 + random.int(below: 4)
                let move: LatinMove = switch random.int(below: 12) {
                case 0: .fillNotes
                case 1: .erase(cell: cell)
                case 2: .setNotes([.init(cell: cell, digits: DigitSet(digit))])
                case 3...6: .place(cell: cell, digit: digit)
                default: .toggleNote(cell: cell, digit: digit)
                }
                if TowersRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { #expect($0.board == state.board) })
        #expect(TowersBoard(rows: state.board.rows) == state.board)
    }

    @Test func cluesCountFromTheirOwnSide() throws {
        let board = try #require(TowersBoard(rows: [".3...", "1...2", ".....", ".....", ".1..."]))
        #expect(board.clues[board.clueIndex(.top, 0)] == 3)
        #expect(board.sightline(ofClue: board.clueIndex(.bottom, 0)) == [6, 3, 0])
        #expect(board.sightline(ofClue: board.clueIndex(.right, 0)) == [2, 1, 0])
        #expect(board.name(ofClue: board.clueIndex(.right, 0)) == "a pista 2 à direita da linha 1")
        let state = try #require(TowersState(board: board, values: [1, 0, 0, 2, 0, 0, 3, 0, 0]))
        #expect(state.status(ofClue: board.clueIndex(.top, 0)) == .satisfied)
        #expect(state.status(ofClue: board.clueIndex(.bottom, 0)) == .satisfied)
        #expect(state.status(ofClue: board.clueIndex(.left, 0)) == .open)
        let wrong = try #require(TowersState(board: board, values: [1, 2, 3, 0, 0, 0, 0, 0, 0]))
        #expect(wrong.status(ofClue: board.clueIndex(.left, 0)) == .wrong)
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(TowersBoard(rows: [".4...", ".....", ".....", ".....", "....."]) == nil)
        #expect(TowersBoard(rows: ["....", "....", "....", "...."]) == nil)
        let state = try TowersRules.newGame(options: TowersOptions(size: .four), seed: 1)
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(TowersState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        let broken = text.replacingOccurrences(of: "\"side\":4", with: "\"side\":3")
        #expect(broken != text)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(TowersState.self, from: Data(broken.utf8)) }
    }
}

@Suite struct TowersHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: TowersOptions) throws {
        var state = try TowersRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = TowersRules.hint(for: state) {
            #expect(!hint.explanation.isEmpty && !hint.targets.isEmpty)
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(TowersRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 400)
        }
        #expect(TowersRules.status(of: state) == .finished(.solved))
    }

    /// Números errados e anotações erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5)
        for seed in UInt64(0)..<20 {
            var state = try TowersRules.newGame(options: TowersOptions(size: .five, difficulty: .medium), seed: seed)
            for cell in state.entries.values.indices where state.board.givens[cell] == 0 {
                let digit = 1 + random.int(below: 5)
                let move: LatinMove = random.chance(1, in: 4) ? .place(cell: cell, digit: digit) : .toggleNote(cell: cell, digit: digit)
                state = TowersRules.applying(move, to: state) ?? state
            }
            var count = 0
            while let hint = TowersRules.hint(for: state) {
                state = try #require(TowersRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 400)
            }
            #expect(TowersRules.status(of: state) == .finished(.solved))
        }
    }

    @Test func noHintWithoutAUniqueSolution() {
        let blank = TowersBoard(side: 4, clues: Array(repeating: nil, count: 16))!
        #expect(TowersRules.hint(for: TowersState(board: blank)) == nil)
    }
}
