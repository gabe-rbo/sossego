import Foundation
import LatinKit
import SuiteCore
import SuiteTestSupport
import Testing
@testable import KeenRules

/// Referência lenta e independente: preenche casa por casa e faz as contas só com a grade cheia.
private enum BruteForce {
    static func holds(_ cage: KeenCage, _ values: [Int]) -> Bool {
        let digits = cage.cells.map { values[$0] }.sorted(by: >)
        switch cage.operation {
        case nil: return digits == [cage.result]
        case .add: return digits.reduce(0, +) == cage.result
        case .multiply: return digits.reduce(1, *) == cage.result
        case .subtract: return digits[0] - digits[1] == cage.result
        case .divide: return digits[1] * cage.result == digits[0]
        }
    }

    static func solutions(of board: KeenBoard) -> [[Int]] {
        let side = board.side
        var values = Array(repeating: 0, count: side * side), found: [[Int]] = []
        func fill(_ cell: Int) {
            guard cell < values.count else {
                if board.cages.allSatisfy({ holds($0, values) }) { found.append(values) }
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

/// Cercados ao acaso, com contas certas ou, às vezes, uma errada.
private func randomBoard(_ random: inout SeededGenerator) -> KeenBoard {
    let side = 3 + random.int(below: 2)
    let square = randomLatinSquare(side: side, &random)
    var owner = Array(repeating: -1, count: side * side), groups: [[Int]] = []
    for start in random.shuffled(owner.indices) where owner[start] == -1 {
        var group = [start]
        owner[start] = groups.count
        for _ in 0..<random.int(below: 5) {
            guard let next = random.element(of: group.flatMap { neighbors(of: $0, side: side) }.filter { owner[$0] == -1 }) else { break }
            owner[next] = groups.count
            group.append(next)
        }
        groups.append(group)
    }
    return KeenBoard(side: side, cages: groups.map { cells in
        let cells = cells.sorted(), digits = cells.map { square[$0] }
        let lie = random.chance(1, in: 60) ? 1 : 0
        let operation = cells.count == 1 ? nil : random.element(of: KeenOperation.allCases.filter { $0.result(digits) != nil })
        return KeenCage(cells: cells, operation: operation, result: (operation?.result(digits) ?? digits[0]) + lie)
    })!
}

private let allOptions = KeenSize.allCases.flatMap { size in
    LatinDifficulty.allCases.flatMap { level in
        KeenArithmetic.allCases.map { KeenOptions(size: size, difficulty: level, arithmetic: $0) }
    }
}

@Suite struct KeenSolverTests {
    @Test func solutionCountsMatchTheReference() {
        var random = SeededGenerator(seed: 2), counts = [0, 0, 0]
        for _ in 0..<800 {
            let board = randomBoard(&random)
            let truth = BruteForce.solutions(of: board)
            counts[min(2, truth.count)] += 1
            let expected: LatinSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(LatinSolver.solutions(of: board.puzzle) == expected, "\(board.rows) \(board.clueTexts)")
            for step in LatinSolver.deduce(board.puzzle, upTo: .hard).steps {
                for change in step.changes {
                    #expect(truth.allSatisfy { change.digits.contains(DigitSet($0[change.cell])) }, "\(board.rows) \(step)")
                }
            }
        }
        print("Contas, 0/1/2+ soluções:", counts)
        #expect(counts.allSatisfy { $0 >= 40 })
    }

    /// Compara com a lista completa de números possíveis no cercado.
    @Test func cageSupportMatchesEveryChoice() {
        var random = SeededGenerator(seed: 3), impossible = 0
        for _ in 0..<600 {
            let board = randomBoard(&random), side = board.side
            let cage = random.element(of: board.cages)!
            let sets = cage.cells.map { _ in
                (1...side).reduce(into: DigitSet()) { if random.chance(4, in: 5) { $0.insert(DigitSet($1)) } }
            }
            var expected = sets.map { _ in DigitSet() }
            var choices: [[Int]] = [[]]
            for set in sets { choices = choices.flatMap { c in set.digits.map { c + [$0] } } }
            for choice in choices {
                var values = Array(repeating: 0, count: side * side)
                for (cell, digit) in zip(cage.cells, choice) { values[cell] = digit }
                let repeats = cage.cells.contains { cell in
                    LatinPuzzle.peers(of: cell, side: side).contains { values[$0] == values[cell] }
                }
                if !repeats, BruteForce.holds(cage, values) {
                    for (i, digit) in choice.enumerated() { expected[i].insert(DigitSet(digit)) }
                }
            }
            #expect(cageSupport(sets, cage: cage, side: side) == (expected[0].isEmpty ? nil : expected))
            if expected[0].isEmpty { impossible += 1 }
        }
        #expect(impossible > 40 && impossible < 500)
    }
}

@Suite struct KeenGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: KeenOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try KeenRules.newGame(options: options, seed: seed)
            let board = state.board
            #expect(board.side == options.size.rawValue)
            #expect(state == KeenState(board: board), "a partida começa vazia")
            #expect(try KeenRules.newGame(options: options, seed: seed) == state)
            #expect(board.cages.allSatisfy { $0.operation.map(options.arithmetic.operations.contains) ?? true })
            guard case .unique(let solution) = LatinSolver.solutions(of: board.puzzle) else {
                Issue.record("sem solução única: \(board.rows) \(board.clueTexts)")
                continue
            }
            if options.size == .four { #expect(BruteForce.solutions(of: board) == [solution]) }
            #expect(KeenRules.status(of: KeenState(board: board, values: solution)!) == .finished(.solved))
            for difficulty in LatinDifficulty.allCases {
                let outcome = LatinSolver.deduce(board.puzzle, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(solution) : .stuck), "\(board.rows) \(board.clueTexts)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try KeenRules.newGame(options: KeenOptions(size: .five, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["ABBBB", "ACCCC", "ADDEE", "FGDHI", "FGGJJ"])
        #expect(board.clueTexts == ["60*", "11+", "12+", "7+", "1-", "1-", "8+", "3", "5", "3-"])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try KeenRules.newGame(options: KeenOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try KeenRules.newGame(options: KeenOptions(size: .seven, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `KEEN_SAMPLES=100 scripts/jogos rules Keen generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["KEEN_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var (cages, alone) = (0, 0)
            let times = try (0..<samples).map { seed in
                var board: KeenBoard?
                let time = try ContinuousClock().measure {
                    board = try KeenRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                cages += board!.cages.count
                alone += board!.cages.count { $0.operation == nil }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            print("Contas \(options.size.title) \(options.difficulty.title) \(options.arithmetic.title): p50 \(percentile(0.5)) ms,",
                  "p95 \(percentile(0.95)) ms, máx \(percentile(1)) ms, cercados \(cages / samples), sozinhas \(Double(alone) / Double(samples))")
        }
    }
}

@Suite struct KeenRulesTests {
    @Test func followsTheRulesContract() throws {
        let options = KeenOptions(size: .four)
        let state = try KeenRules.newGame(options: options, seed: 3)
        try checkRules(KeenRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                let cell = random.int(below: 16), digit = 1 + random.int(below: 4)
                let move: LatinMove = switch random.int(below: 12) {
                case 0: .fillNotes
                case 1: .erase(cell: cell)
                case 2: .setNotes([.init(cell: cell, digits: DigitSet(digit))])
                case 3...6: .place(cell: cell, digit: digit)
                default: .toggleNote(cell: cell, digit: digit)
                }
                if KeenRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { #expect($0.board == state.board) })
        #expect(KeenBoard(rows: state.board.rows, clues: state.board.clueTexts) == state.board)
    }

    @Test func cagesDoTheirSums() throws {
        // 1 2 3
        // 3 1 2
        // 2 3 1
        let board = try #require(KeenBoard(rows: ["AAB", "CDB", "CDD"], clues: ["2/", "1-", "6*", "5+"]))
        #expect(board.cages.map(\.label) == ["2÷", "1−", "6×", "5+"])
        let solved = try #require(KeenState(board: board, values: [1, 2, 3, 3, 1, 2, 2, 3, 1]))
        #expect(solved.isSolved)
        let open = try #require(KeenState(board: board, values: [1, 0, 3, 3, 1, 2, 3, 3, 1]))
        #expect((0..<4).map(open.status) == [.open, .satisfied, .wrong, .satisfied])
        #expect(!open.isSolved)
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(KeenBoard(rows: ["AAB", "CDB", "CDD"], clues: ["2/", "1-", "6*"]) == nil, "falta uma conta")
        #expect(KeenBoard(rows: ["AAB", "CDB", "CDD"], clues: ["2/", "1-", "6*", "5-"]) == nil, "diferença de três casas")
        #expect(KeenBoard(rows: ["AAB", "CDB", "CDD"], clues: ["2", "1-", "6*", "5+"]) == nil, "sem operação")
        #expect(KeenBoard(rows: ["ABA", "ABA", "BBB"], clues: ["5+", "5+"]) == nil, "cercado partido")
        let state = try KeenRules.newGame(options: KeenOptions(size: .four), seed: 1)
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(KeenState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        let broken = text.replacingOccurrences(of: "\"side\":4", with: "\"side\":3")
        #expect(broken != text)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(KeenState.self, from: Data(broken.utf8)) }
    }
}

@Suite struct KeenHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: KeenOptions) throws {
        var state = try KeenRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = KeenRules.hint(for: state) {
            #expect(!hint.explanation.isEmpty && !hint.targets.isEmpty)
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(KeenRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 400)
        }
        #expect(KeenRules.status(of: state) == .finished(.solved))
    }

    /// Números errados e anotações erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5)
        for seed in UInt64(0)..<20 {
            var state = try KeenRules.newGame(options: KeenOptions(size: .five, difficulty: .medium), seed: seed)
            for cell in state.entries.values.indices {
                let digit = 1 + random.int(below: 5)
                let move: LatinMove = random.chance(1, in: 4) ? .place(cell: cell, digit: digit) : .toggleNote(cell: cell, digit: digit)
                state = KeenRules.applying(move, to: state) ?? state
            }
            var count = 0
            while let hint = KeenRules.hint(for: state) {
                state = try #require(KeenRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 400)
            }
            #expect(KeenRules.status(of: state) == .finished(.solved))
        }
    }

    @Test func noHintWithoutAUniqueSolution() {
        let board = KeenBoard(rows: ["AAB", "CCB", "DDD"], clues: ["3+", "4+", "5+", "6+"])!
        #expect(BruteForce.solutions(of: board).count != 1)
        #expect(KeenRules.hint(for: KeenState(board: board)) == nil)
    }
}
