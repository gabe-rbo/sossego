import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import SinglesRules

/// Referência lenta e independente: todos os desenhos sem riscadas vizinhas e com o resto ligado, conferidos um a um.
private struct Reference {
    let size: GridSize
    let patterns: [[SinglesMark]]

    init(_ size: GridSize) {
        self.size = size
        patterns = (0..<1 << size.count).compactMap { bits in
            func isShaded(_ row: Int, _ column: Int) -> Bool { bits >> (row * size.columns + column) & 1 == 1 }
            var whites = 0, seen: Set<[Int]> = []
            for row in 0..<size.rows {
                for column in 0..<size.columns {
                    if isShaded(row, column) {
                        if row + 1 < size.rows && isShaded(row + 1, column) || column + 1 < size.columns && isShaded(row, column + 1) { return nil }
                    } else { whites += 1 }
                }
            }
            // Caminha a partir da primeira casa livre e conta quantas alcança.
            var stack = [(0..<size.rows).flatMap { row in (0..<size.columns).map { [row, $0] } }.first { !isShaded($0[0], $0[1]) }!]
            while let place = stack.popLast() {
                guard (0..<size.rows).contains(place[0]), (0..<size.columns).contains(place[1]), !isShaded(place[0], place[1]),
                      seen.insert(place).inserted
                else { continue }
                for (down, right) in [(0, 1), (1, 0), (0, -1), (-1, 0)] { stack.append([place[0] + down, place[1] + right]) }
            }
            guard seen.count == whites else { return nil }
            return (0..<size.count).map { bits >> $0 & 1 == 1 ? .shaded : .kept }
        }
    }

    func solutions(of board: SinglesBoard) -> [[SinglesMark]] {
        patterns.filter { marks in
            board.rows.indices.allSatisfy { row in
                let left = (0..<size.columns).filter { marks[row * size.columns + $0] == .kept }.map { board.rows[row][$0] }
                return Set(left).count == left.count
            } && (0..<size.columns).allSatisfy { column in
                let left = (0..<size.rows).filter { marks[$0 * size.columns + column] == .kept }.map { board.rows[$0][column] }
                return Set(left).count == left.count
            }
        }
    }
}

private let allOptions = SinglesSize.allCases.flatMap { size in
    SinglesDifficulty.allCases.map { SinglesOptions(size: size, difficulty: $0) }
}

private func solved(_ board: SinglesBoard, _ marks: [SinglesMark]) -> SinglesState { SinglesState(board: board, marks: marks)! }

@Suite struct SinglesSolverTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 4), counts = [0, 0, 0], used: [SinglesTechnique: Int] = [:]
        let references = [GridSize(rows: 3, columns: 4), GridSize(rows: 4, columns: 4)].map(Reference.init)
        for _ in 0..<1500 {
            let reference = random.element(of: references)!, size = reference.size
            // Um desenho possível: nas casas que ficam, um quadrado sem repetição; nas outras, um número qualquer.
            let marks = random.element(of: reference.patterns)!, order = random.shuffled(1...4)
            let numbers = (0..<size.count).map { cell in
                marks[cell] == .shaded || random.chance(1, in: 40) ? 1 + random.int(below: 4)
                    : order[(cell / size.columns + cell % size.columns) % 4]
            }
            let board = SinglesBoard(size: size, numbers: numbers)!
            let name = "\(board.rows)"
            let truth = reference.solutions(of: board)
            counts[min(2, truth.count)] += 1
            let expected: SinglesSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(SinglesSolver.solutions(of: board) == expected, "\(name)")
            #expect(SinglesSolver.uniqueSolution(of: board) == (truth.count == 1 ? truth[0] : nil), "\(name)")
            for step in SinglesSolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                for change in step.changes {
                    #expect(truth.allSatisfy { $0[change.cell] == change.mark }, "\(name) \(step)")
                }
            }
            for difficulty in SinglesDifficulty.allCases {
                let undecided = SinglesSolver.undecided(board, upTo: difficulty)
                switch SinglesSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let marks): #expect(undecided == 0 && truth == [marks], "\(name)")
                case .stuck: #expect(undecided ?? 0 > 0, "\(name)")
                case .contradiction: #expect(undecided == nil && truth.isEmpty, "\(name)")
                }
            }
            if let first = truth.first { #expect(SinglesRules.status(of: SinglesState(board: board, marks: first)!) == .finished(.solved)) }
        }
        print("Repetidos, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 40 })
        #expect(SinglesTechnique.allCases.allSatisfy { used[$0, default: 0] >= ($0 == .cut ? 10 : 20) })
    }
}

@Suite struct SinglesGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: SinglesOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try SinglesRules.newGame(options: options, seed: seed)
            let board = state.board, name = "\(board.rows)"
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == SinglesState(board: board), "a partida começa sem marcas")
            #expect(try SinglesRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let marks) = SinglesSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(name)")
                continue
            }
            #expect(SinglesRules.status(of: solved(board, marks)) == .finished(.solved))
            for difficulty in SinglesDifficulty.allCases {
                let outcome = SinglesSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(marks) : .stuck), "\(name)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try SinglesRules.newGame(options: SinglesOptions(size: .medium, difficulty: .hard), seed: 42).board
        #expect(board.rows == [
            [6, 3, 5, 2, 6, 8, 3, 1], [7, 5, 3, 4, 1, 2, 6, 2], [2, 5, 1, 8, 4, 5, 8, 5], [3, 2, 2, 8, 6, 1, 5, 7],
            [3, 6, 7, 6, 2, 2, 1, 3], [5, 8, 8, 1, 7, 7, 3, 6], [1, 3, 6, 5, 8, 4, 7, 2], [4, 5, 8, 7, 6, 6, 1, 3],
        ])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try SinglesRules.newGame(options: SinglesOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try SinglesRules.newGame(options: SinglesOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `SINGLES_SAMPLES=100 scripts/jogos rules Singles generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["SINGLES_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var used: [SinglesTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var board: SinglesBoard?
                let time = try ContinuousClock().measure {
                    board = try SinglesRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                for step in SinglesSolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = SinglesTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Repetidos \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms; \(techniques)")
        }
    }
}

@Suite struct SinglesRulesTests {
    private let board = SinglesBoard(rows: [[1, 2, 3], [2, 2, 1], [3, 1, 2]])!
    private func marks(_ text: String) -> [SinglesMark] { text.compactMap(SinglesMark.init) }

    @Test func followsTheRulesContract() throws {
        let options = SinglesOptions()
        let start = try SinglesRules.newGame(options: options, seed: 3)
        try checkRules(SinglesRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                let move = SinglesMove(random.element(of: SinglesMark.allCases)!, at: random.int(below: state.marks.count))
                if SinglesRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(SinglesState(board: state.board, marks: state.marks) == state)
        })
        #expect(SinglesBoard(rows: start.board.rows) == start.board)
    }

    @Test func movesAndVictory() throws {
        let start = SinglesState(board: board)
        #expect(SinglesRules.applying(SinglesMove(.shaded, at: 9), to: start) == nil)
        #expect(SinglesRules.applying(SinglesMove(changes: []), to: start) == nil)
        #expect(SinglesRules.applying(SinglesMove(.empty, at: 1), to: start) == nil, "nada muda")
        #expect(SinglesAnalysis(of: start).repeatedCount == 3)
        // 1 2 3 / 2 # 1 / 3 1 2: as que ficam não precisam de marca.
        let end = try #require(SinglesState(board: board, marks: marks("....#....")))
        #expect(SinglesRules.status(of: end) == .finished(.solved))
        let touching = SinglesAnalysis(of: SinglesState(board: board, marks: marks("##..o#..o"))!)
        #expect(touching.touching == [0, 1] && touching.clashing.isEmpty && !touching.isSolved)
        let clashing = SinglesAnalysis(of: SinglesState(board: board, marks: marks(".o..o...."))!)
        #expect(clashing.clashing == [1, 4])
        let enclosed = SinglesAnalysis(of: SinglesState(board: board, marks: marks(".#.#....."))!)
        #expect(enclosed.enclosed == [0] && !enclosed.isSolved)
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(SinglesBoard(rows: [[1, 2], [1]]) == nil)
        #expect(SinglesBoard(rows: [[1, 2], [3, 1]]) == nil)
        #expect(SinglesBoard(rows: [[0, 2], [2, 1]]) == nil)
        let state = try #require(SinglesRules.applying(SinglesMove(.shaded, at: 1), to: SinglesState(board: board)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(SinglesState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        for new in ["\".#......\"", "\".x.......\""] {
            let broken = text.replacingOccurrences(of: "\".#.......\"", with: new)
            #expect(broken != text)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(SinglesState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct SinglesHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: SinglesOptions) throws {
        var state = try SinglesRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = SinglesRules.hint(for: state) {
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(SinglesRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 300)
        }
        #expect(SinglesRules.status(of: state) == .finished(.solved))
    }

    /// Marcas erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5), phrases: Set<String> = []
        for seed in UInt64(0)..<24 {
            var state = try SinglesRules.newGame(options: SinglesOptions(difficulty: SinglesDifficulty.allCases[Int(seed % 3)]), seed: seed)
            for cell in state.marks.indices where random.chance(1, in: 5) {
                state = SinglesRules.applying(SinglesMove(random.chance(1, in: 2) ? .shaded : .kept, at: cell), to: state) ?? state
            }
            var count = 0
            while let hint = SinglesRules.hint(for: state) {
                #expect(hint.move.changes.allSatisfy { ($0.mark == .empty) == (state.marks[$0.cell] != .empty) })
                phrases.insert(hint.explanation)
                state = try #require(SinglesRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 300)
            }
            #expect(SinglesRules.status(of: state) == .finished(.solved))
        }
        print("Repetidos, frases das dicas:")
        for phrase in phrases.sorted() { print("•", phrase) }
    }

    @Test func noHintWithoutAUniqueSolution() {
        let board = SinglesBoard(rows: [[1, 2], [2, 1]])!
        #expect(SinglesRules.hint(for: SinglesState(board: board)) == nil)
    }
}
