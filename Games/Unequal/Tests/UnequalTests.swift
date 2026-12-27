import Foundation
import LatinKit
import SuiteCore
import SuiteTestSupport
import Testing
@testable import UnequalRules

/// Referência lenta e independente: preenche casa por casa e só lê os sinais do texto, com a grade cheia.
private enum BruteForce {
    static func holds(_ text: [[Character]], _ values: [Int], side: Int) -> Bool {
        func value(_ row: Int, _ column: Int) -> Int { values[row / 2 * side + column / 2] }
        for (row, line) in text.enumerated() {
            for (column, symbol) in line.enumerated() {
                let isGood = switch symbol {
                case "<": value(row, column - 1) < value(row, column + 1)
                case ">": value(row, column - 1) > value(row, column + 1)
                case "^": value(row - 1, column) < value(row + 1, column)
                case "v": value(row - 1, column) > value(row + 1, column)
                case "1"..."9": value(row, column) == symbol.wholeNumberValue
                default: true
                }
                if !isGood { return false }
            }
        }
        return true
    }

    static func solutions(of board: UnequalBoard) -> [[Int]] {
        let side = board.side, text = board.rows.map(Array.init)
        var values = Array(repeating: 0, count: side * side), found: [[Int]] = []
        func fill(_ cell: Int) {
            guard cell < values.count else {
                if holds(text, values, side: side) { found.append(values) }
                return
            }
            let row = cell / side, column = cell % side
            for digit in 1...side {
                if (0..<column).contains(where: { values[row * side + $0] == digit })
                    || (0..<row).contains(where: { values[$0 * side + column] == digit }) { continue }
                values[cell] = digit
                fill(cell + 1)
            }
            values[cell] = 0
        }
        fill(0)
        return found
    }
}

private func randomBoard(_ random: inout SeededGenerator) -> UnequalBoard {
    let side = 3 + random.int(below: 2)
    let square = randomLatinSquare(side: side, &random)
    let shown = 2 + random.int(below: 9)
    let signs = (0..<UnequalBoard.signCount(side: side)).map { index -> UnequalSign? in
        guard random.chance(shown, in: 12) else { return nil }
        let (first, second) = UnequalBoard.cells(ofSign: index, side: side)
        return (square[first] < square[second]) != random.chance(1, in: 60) ? .less : .greater
    }
    let givens = square.map { random.chance(1, in: 12) ? $0 : 0 }
    return UnequalBoard(side: side, givens: givens, signs: signs)!
}

private let allOptions = UnequalSize.allCases.flatMap { size in
    LatinDifficulty.allCases.map { UnequalOptions(size: size, difficulty: $0) }
}

@Suite struct UnequalSolverTests {
    @Test func orderedSupportMatchesEveryPair() {
        for a in UInt16(0)..<64 {
            for b in UInt16(0)..<64 {
                let sets = [DigitSet(rawValue: a << 1), DigitSet(rawValue: b << 1)]
                let pairs = sets[0].digits.flatMap { x in sets[1].digits.filter { x < $0 }.map { (x, $0) } }
                let expected = [pairs.map(\.0), pairs.map(\.1)].map { $0.reduce(into: DigitSet()) { $0.insert(DigitSet($1)) } }
                #expect(orderedSupport(sets) == (pairs.isEmpty ? nil : expected))
            }
        }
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
        print("Desigualdades, 0/1/2+ soluções:", counts)
        #expect(counts.allSatisfy { $0 >= 40 })
    }
}

@Suite struct UnequalGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: UnequalOptions) throws {
        for seed in UInt64(0)..<5 {
            let state = try UnequalRules.newGame(options: options, seed: seed)
            let puzzle = state.board.puzzle.0
            #expect(state.board.side == options.size.rawValue)
            #expect(state == UnequalState(board: state.board), "a partida começa vazia")
            #expect(try UnequalRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let solution) = LatinSolver.solutions(of: puzzle) else {
                Issue.record("sem solução única: \(state.board.rows)")
                continue
            }
            if options.size == .four { #expect(BruteForce.solutions(of: state.board) == [solution]) }
            #expect(UnequalRules.status(of: UnequalState(board: state.board, values: solution)!) == .finished(.solved))
            for difficulty in LatinDifficulty.allCases {
                let outcome = LatinSolver.deduce(puzzle, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(solution) : .stuck), "\(state.board.rows)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try UnequalRules.newGame(options: UnequalOptions(size: .five, difficulty: .hard), seed: 42).board
        #expect(board.rows == [
            ". . . . .", "    v v  ", ". .<. . .", "         ", ". . . .>.", "      ^  ", ".<.<. . .", "      ^ v", ". . . . .",
        ])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try UnequalRules.newGame(options: UnequalOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try UnequalRules.newGame(options: UnequalOptions(size: .seven, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `UNEQUAL_SAMPLES=100 scripts/jogos rules Unequal generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["UNEQUAL_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var (signs, givens) = (0, 0)
            let times = try (0..<samples).map { seed in
                var board: UnequalBoard?
                let time = try ContinuousClock().measure {
                    board = try UnequalRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                signs += board!.signs.count { $0 != nil }
                givens += board!.givens.count { $0 != 0 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            print("Desigualdades \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms,",
                  "p95 \(percentile(0.95)) ms, máx \(percentile(1)) ms, sinais \(signs / samples), números \(givens / samples)")
        }
    }
}

@Suite struct UnequalRulesTests {
    @Test func followsTheRulesContract() throws {
        let state = try UnequalRules.newGame(options: UnequalOptions(size: .four), seed: 3)
        try checkRules(UnequalRules.self, options: UnequalOptions(size: .four), seed: 3, choose: { state, random in
            while true {
                let cell = random.int(below: 16), digit = 1 + random.int(below: 4)
                let move: LatinMove = switch random.int(below: 12) {
                case 0: .fillNotes
                case 1: .erase(cell: cell)
                case 2: .setNotes([.init(cell: cell, digits: DigitSet(digit))])
                case 3...6: .place(cell: cell, digit: digit)
                default: .toggleNote(cell: cell, digit: digit)
                }
                if UnequalRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { #expect($0.board == state.board) })
        #expect(UnequalBoard(rows: state.board.rows) == state.board)
    }

    @Test func signsPointToTheSmallerNumber() throws {
        let board = try #require(UnequalBoard(rows: [".<. .", "v    ", ". 3>.", "    ^", ". . ."]))
        #expect(board.signs.indices.filter { board.signs[$0] != nil }.map { board.cells(ofSign: $0).first } == [0, 4, 0, 5])
        #expect(board.givens == [0, 0, 0, 0, 3, 0, 0, 0, 0])
        let solved = try #require(UnequalState(board: board, values: [2, 1, 3, 1, 3, 2, 3, 2, 1]))
        // 2 < 1 não vale; 2 > 1 vale; 3 > 2 vale; 2 < 1 não vale.
        #expect(board.signs.indices.compactMap(solved.status) == [.wrong, .satisfied, .satisfied, .wrong])
        #expect(!solved.isSolved)
        let open = try #require(UnequalState(board: board, values: [2, 0, 3, 0, 3, 2, 3, 2, 1]))
        #expect(board.signs.indices.compactMap(open.status) == [.open, .satisfied, .open, .wrong])
        #expect(UnequalState(board: board, values: Array(repeating: 1, count: 9)) == nil, "contraria um número impresso")
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(UnequalBoard(rows: [".<. .", "v    ", ". 4>.", "    ^", ". . ."]) == nil, "número grande demais")
        #expect(UnequalBoard(rows: [".^. .", "     ", ". . .", "     ", ". . ."]) == nil, "sinal deitado")
        #expect(UnequalBoard(rows: [". . .", "     ", ". . .", "     "]) == nil)
        let state = try UnequalRules.newGame(options: UnequalOptions(size: .four), seed: 1)
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(UnequalState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        let broken = text.replacingOccurrences(of: "\"side\":4", with: "\"side\":3")
        #expect(broken != text)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(UnequalState.self, from: Data(broken.utf8)) }
    }
}

@Suite struct UnequalHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: UnequalOptions) throws {
        var state = try UnequalRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = UnequalRules.hint(for: state) {
            #expect(!hint.explanation.isEmpty && !hint.targets.isEmpty)
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(UnequalRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 400)
        }
        #expect(UnequalRules.status(of: state) == .finished(.solved))
    }

    /// Números errados e anotações erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5)
        for seed in UInt64(0)..<20 {
            var state = try UnequalRules.newGame(options: UnequalOptions(size: .five, difficulty: .medium), seed: seed)
            for cell in state.entries.values.indices where state.board.givens[cell] == 0 {
                let digit = 1 + random.int(below: 5)
                let move: LatinMove = random.chance(1, in: 4) ? .place(cell: cell, digit: digit) : .toggleNote(cell: cell, digit: digit)
                state = UnequalRules.applying(move, to: state) ?? state
            }
            var count = 0
            while let hint = UnequalRules.hint(for: state) {
                state = try #require(UnequalRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 400)
            }
            #expect(UnequalRules.status(of: state) == .finished(.solved))
        }
    }

    @Test func noHintWithoutAUniqueSolution() {
        let blank = UnequalBoard(side: 4, signs: Array(repeating: nil, count: UnequalBoard.signCount(side: 4)))!
        #expect(UnequalRules.hint(for: UnequalState(board: blank)) == nil)
    }
}
