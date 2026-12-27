import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import UnrulyRules

/// Referência lenta e independente: lista todas as fileiras possíveis, monta linha por linha e só no fim confere as colunas.
private func bruteForce(_ board: UnrulyBoard) -> [[UnrulyMark]] {
    let side = board.side
    func isValid(_ line: [Character]) -> Bool {
        let text = String(line)
        return line.count { $0 == "0" } * 2 == side && !text.contains("000") && !text.contains("111")
    }
    let lines = (0..<1 << side).map { number in (0..<side).map { number >> $0 & 1 == 1 ? Character("1") : "0" } }.filter(isValid)
    let rows = board.rows.map(Array.init)
    var found: [[UnrulyMark]] = []
    func stack(_ grid: [[Character]]) {
        guard grid.count < side else {
            if (0..<side).allSatisfy({ column in isValid(grid.map { $0[column] }) }) { found.append(grid.joined().compactMap(UnrulyMark.init)) }
            return
        }
        for line in lines where zip(line, rows[grid.count]).allSatisfy({ $1 == "." || $0 == $1 }) { stack(grid + [line]) }
    }
    stack([])
    return found
}

/// Um tabuleiro pequeno com algumas casas de uma solução. Às vezes uma delas mente.
private func randomBoard(_ random: inout SeededGenerator, _ pool: [Int: [[UnrulyMark]]]) -> UnrulyBoard {
    let side = random.chance(1, in: 3) ? 4 : 6
    var marks = random.element(of: pool[side]!)!
    let shown = 4
    for cell in marks.indices where !random.chance(shown, in: 12) { marks[cell] = .empty }
    if random.chance(1, in: 6), let cell = random.element(of: marks.indices.filter { marks[$0] != .empty }) { marks[cell] = marks[cell].opposite }
    return UnrulyBoard(side: side, givens: marks)!
}

private let allOptions = UnrulySize.allCases.flatMap { size in
    UnrulyDifficulty.allCases.map { UnrulyOptions(size: size, difficulty: $0) }
}

private func solved(_ board: UnrulyBoard, _ marks: [UnrulyMark]) -> UnrulyState { UnrulyState(board: board, marks: marks)! }

@Suite struct UnrulySolverTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 4), counts = [0, 0, 0], used: [UnrulyTechnique: Int] = [:]
        // Todas as grades 4 × 4 e uma amostra das 6 × 6, com a primeira linha e a primeira coluna fixas.
        let pool = [4: bruteForce(UnrulyBoard(rows: ["....", "....", "....", "...."])!),
                    6: ["001011", "010011", "100101", "110010"].flatMap { first in
                        bruteForce(UnrulyBoard(rows: [first, "1.....", "0.1...", "1.0...", "0.....", "......"])!)
                    }]
        // Quantidade conhecida: 90 grades 4 × 4.
        #expect(pool[4]!.count == 90 && pool[6]!.count > 20)
        for _ in 0..<900 {
            let board = randomBoard(&random, pool)
            let name = "\(board.rows)"
            let truth = bruteForce(board)
            counts[min(2, truth.count)] += 1
            let expected: UnrulySolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(UnrulySolver.solutions(of: board) == expected, "\(name)")
            #expect(UnrulySolver.uniqueSolution(of: board) == (truth.count == 1 ? truth[0] : nil), "\(name)")
            for step in UnrulySolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                for change in step.changes {
                    #expect(truth.allSatisfy { $0[change.cell] == change.mark }, "\(name) \(step)")
                }
            }
            for difficulty in UnrulyDifficulty.allCases {
                let undecided = UnrulySolver.undecided(board, upTo: difficulty)
                switch UnrulySolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let marks): #expect(undecided == 0 && truth == [marks], "\(name)")
                case .stuck: #expect(undecided ?? 0 > 0, "\(name)")
                case .contradiction: #expect(undecided == nil && truth.isEmpty, "\(name)")
                }
            }
            if let first = truth.first { #expect(UnrulyRules.status(of: solved(board, first)) == .finished(.solved)) }
        }
        print("Binário, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 40 })
        #expect(UnrulyTechnique.allCases.allSatisfy { used[$0, default: 0] >= ($0 == .refuted ? 10 : 20) })
    }
}

@Suite struct UnrulyGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: UnrulyOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try UnrulyRules.newGame(options: options, seed: seed)
            let board = state.board, name = "\(board.rows)"
            #expect(board.side == options.size.rawValue)
            #expect(state == UnrulyState(board: board), "a partida começa só com as casas impressas")
            #expect(try UnrulyRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let marks) = UnrulySolver.solutions(of: board) else {
                Issue.record("sem solução única: \(name)")
                continue
            }
            #expect(UnrulyRules.status(of: solved(board, marks)) == .finished(.solved))
            for difficulty in UnrulyDifficulty.allCases {
                let outcome = UnrulySolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(marks) : .stuck), "\(name)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try UnrulyRules.newGame(options: UnrulyOptions(size: .eight, difficulty: .hard), seed: 42).board
        #expect(board.rows == [".....1..", "01..0...", "........", "....0...", "..0....0", ".1......", ".1...1..", "00.0.1.."])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try UnrulyRules.newGame(options: UnrulyOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try UnrulyRules.newGame(options: UnrulyOptions(size: .twelve, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `UNRULY_SAMPLES=100 scripts/jogos rules Unruly generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["UNRULY_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var used: [UnrulyTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var board: UnrulyBoard?
                let time = try ContinuousClock().measure {
                    board = try UnrulyRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                for step in UnrulySolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = UnrulyTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Binário \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms; \(techniques)")
        }
    }
}

@Suite struct UnrulyRulesTests {
    private let board = UnrulyBoard(rows: ["0..1", "....", "....", "1..."])!

    @Test func followsTheRulesContract() throws {
        let options = UnrulyOptions()
        let start = try UnrulyRules.newGame(options: options, seed: 3)
        try checkRules(UnrulyRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                let move = UnrulyMove(random.element(of: UnrulyMark.allCases)!, at: random.int(below: state.marks.count))
                if UnrulyRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(UnrulyState(board: state.board, marks: state.marks) == state)
        })
        #expect(UnrulyBoard(rows: start.board.rows) == start.board)
    }

    @Test func movesAndVictory() throws {
        let start = UnrulyState(board: board)
        #expect(UnrulyRules.applying(UnrulyMove(.one, at: 0), to: start) == nil, "impressa")
        #expect(UnrulyRules.applying(UnrulyMove(.one, at: 16), to: start) == nil)
        #expect(UnrulyRules.applying(UnrulyMove(changes: []), to: start) == nil)
        #expect(UnrulyRules.applying(UnrulyMove(.empty, at: 1), to: start) == nil, "nada muda")
        let end = try #require(UnrulyState(board: board, marks: Array("0011110000111100").compactMap(UnrulyMark.init)))
        #expect(UnrulyRules.status(of: end) == .finished(.solved))
        let wrong = UnrulyAnalysis(of: try #require(UnrulyState(board: board, marks: Array("0001........1...").compactMap(UnrulyMark.init))))
        #expect(wrong.tripled == [0, 1, 2] && wrong.crowded == [0, 1, 2] && !wrong.isSolved && wrong.freeCount == 11)
        let split = UnrulyAnalysis(of: try #require(UnrulyState(board: board, marks: Array("00.10.......1...").compactMap(UnrulyMark.init))))
        #expect(split.tripled.isEmpty && split.crowded.isEmpty)
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(UnrulyBoard(rows: ["0.1", "...", "..."]) == nil, "lado ímpar")
        #expect(UnrulyBoard(rows: ["0.", "."]) == nil)
        #expect(UnrulyBoard(rows: ["02", ".."]) == nil)
        let state = try #require(UnrulyRules.applying(UnrulyMove(.one, at: 1), to: UnrulyState(board: board)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(UnrulyState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        for new in ["\"11.1........1...\"", "\"01.1........1..\"", "\"02.1........1...\""] {
            let broken = text.replacingOccurrences(of: "\"01.1........1...\"", with: new)
            #expect(broken != text)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(UnrulyState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct UnrulyHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: UnrulyOptions) throws {
        var state = try UnrulyRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = UnrulyRules.hint(for: state) {
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(UnrulyRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 300)
        }
        #expect(UnrulyRules.status(of: state) == .finished(.solved))
    }

    /// Marcas erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5), phrases: Set<String> = []
        for seed in UInt64(0)..<24 {
            var state = try UnrulyRules.newGame(options: UnrulyOptions(difficulty: UnrulyDifficulty.allCases[Int(seed % 3)]), seed: seed)
            for cell in state.marks.indices where random.chance(1, in: 5) {
                state = UnrulyRules.applying(UnrulyMove(random.chance(1, in: 2) ? .zero : .one, at: cell), to: state) ?? state
            }
            var count = 0
            while let hint = UnrulyRules.hint(for: state) {
                phrases.insert(hint.explanation)
                state = try #require(UnrulyRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 300)
            }
            #expect(UnrulyRules.status(of: state) == .finished(.solved))
        }
        print("Binário, frases das dicas:")
        for phrase in phrases.sorted() { print("•", phrase) }
    }

    @Test func noHintWithoutAUniqueSolution() {
        let board = UnrulyBoard(rows: ["....", "....", "....", "...."])!
        #expect(UnrulyRules.hint(for: UnrulyState(board: board)) == nil)
    }
}
