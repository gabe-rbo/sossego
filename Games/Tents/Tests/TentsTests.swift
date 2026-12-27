import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import TentsRules

/// Referência lenta e independente: experimenta todos os conjuntos de casas do tamanho certo e só então confere as regras.
private func bruteForce(_ board: TentsBoard) -> [Set<Int>] {
    let columns = board.size.columns, trees = board.trees.indices.filter { board.trees[$0] }
    let free = board.trees.indices.filter { !board.trees[$0] }
    func distance(_ a: Int, _ b: Int) -> (Int, Int) { (abs(a / columns - b / columns), abs(a % columns - b % columns)) }
    /// Tenta dar as barracas às árvores em todas as ordens.
    func matches(_ trees: ArraySlice<Int>, _ tents: Set<Int>) -> Bool {
        guard let tree = trees.first else { return true }
        return tents.contains { tent in
            let (rows, columns) = distance(tree, tent)
            return rows + columns == 1 && matches(trees.dropFirst(), tents.subtracting([tent]))
        }
    }
    var found: [Set<Int>] = []
    func choose(_ index: Int, _ tents: [Int]) {
        if tents.count == trees.count {
            guard (0..<board.size.rows).allSatisfy({ row in tents.count { $0 / columns == row } == board.rowClues[row] }),
                  (0..<columns).allSatisfy({ column in tents.count { $0 % columns == column } == board.columnClues[column] }),
                  matches(trees[...], Set(tents))
            else { return }
            found.append(Set(tents))
            return
        }
        guard index < free.count else { return }
        if tents.allSatisfy({ max(distance($0, free[index]).0, distance($0, free[index]).1) > 1 }) { choose(index + 1, tents + [free[index]]) }
        choose(index + 1, tents)
    }
    choose(0, [])
    return found
}

/// Um acampamento pequeno ao acaso. Às vezes os números mentem.
private func randomBoard(_ random: inout SeededGenerator) -> TentsBoard {
    let size = GridSize(rows: 4 + random.int(below: 2), columns: 5 + random.int(below: 2))
    var trees = Array(repeating: false, count: size.count), tents: [GridPoint] = []
    let wanted = 3 + random.int(below: 5)
    for cell in random.shuffled(size.points) where tents.count < wanted && !trees[size.index(cell)] {
        guard tents.allSatisfy({ max(abs($0.row - cell.row), abs($0.column - cell.column)) > 1 }),
              let tree = random.element(of: size.neighbors(of: cell).filter { !trees[size.index($0)] && !tents.contains($0) })
        else { continue }
        tents.append(cell)
        trees[size.index(tree)] = true
    }
    var rows = (0..<size.rows).map { row in tents.count { $0.row == row } }
    let columns = (0..<size.columns).map { column in tents.count { $0.column == column } }
    if random.chance(1, in: 6) { rows = random.shuffled(rows) }
    return TentsBoard(size: size, trees: trees, rowClues: rows, columnClues: columns)!
}

private let allOptions = TentsSize.allCases.flatMap { size in
    TentsDifficulty.allCases.map { TentsOptions(size: size, difficulty: $0) }
}

private func solved(_ board: TentsBoard, _ tents: Set<Int>) -> TentsState {
    TentsState(board: board, marks: board.trees.indices.map { tents.contains($0) ? .tent : .empty })!
}

@Suite struct TentsSolverTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 4), counts = [0, 0, 0], used: [TentsTechnique: Int] = [:]
        for _ in 0..<4000 {
            let board = randomBoard(&random)
            let name = "\(board.rows) \(board.rowClues) \(board.columnClues)"
            let truth = bruteForce(board)
            counts[min(2, truth.count)] += 1
            let expected: TentsSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(TentsSolver.solutions(of: board) == expected, "\(name)")
            #expect(TentsSolver.uniqueSolution(of: board) == (truth.count == 1 ? truth[0] : nil), "\(name)")
            for step in TentsSolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                for change in step.changes {
                    #expect(truth.allSatisfy { $0.contains(change.cell) == (change.mark == .tent) }, "\(name) \(step)")
                }
            }
            for difficulty in TentsDifficulty.allCases {
                let undecided = TentsSolver.undecided(board, upTo: difficulty)
                switch TentsSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let tents): #expect(undecided == 0 && truth == [tents], "\(name)")
                case .stuck: #expect(undecided ?? 0 > 0, "\(name)")
                case .contradiction: #expect(undecided == nil && truth.isEmpty, "\(name)")
                }
            }
            if let first = truth.first { #expect(TentsRules.status(of: solved(board, first)) == .finished(.solved)) }
        }
        print("Barracas, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 40 })
        #expect(TentsTechnique.allCases.allSatisfy { used[$0, default: 0] >= ($0 == .refuted ? 10 : 20) })
    }
}

@Suite struct TentsGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: TentsOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try TentsRules.newGame(options: options, seed: seed)
            let board = state.board, name = "\(board.rows) \(board.rowClues) \(board.columnClues)"
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == TentsState(board: board), "a partida começa vazia")
            #expect(try TentsRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let tents) = TentsSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(name)")
                continue
            }
            #expect(TentsRules.status(of: solved(board, tents)) == .finished(.solved))
            for difficulty in TentsDifficulty.allCases {
                let outcome = TentsSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(tents) : .stuck), "\(name)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try TentsRules.newGame(options: TentsOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == [".T.T....", ".......T", "..T.....", ".T...TT.", "...T....", "........", "...TT.T.", ".T......"])
        #expect(board.rowClues == [2, 0, 3, 1, 2, 1, 1, 2])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try TentsRules.newGame(options: TentsOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try TentsRules.newGame(options: TentsOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `TENTS_SAMPLES=100 scripts/jogos rules Tents generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["TENTS_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var used: [TentsTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var board: TentsBoard?
                let time = try ContinuousClock().measure {
                    board = try TentsRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                for step in TentsSolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = TentsTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Barracas \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms; \(techniques)")
        }
    }
}

@Suite struct TentsRulesTests {
    /// Árvores em (0,1) e (2,1); barracas em (0,0) e (2,2).
    private let board = TentsBoard(rows: [".T.", "...", ".T."], rowClues: [1, 0, 1], columnClues: [1, 0, 1])!

    @Test func followsTheRulesContract() throws {
        let options = TentsOptions()
        let start = try TentsRules.newGame(options: options, seed: 3)
        try checkRules(TentsRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                let move = TentsMove(random.element(of: TentsMark.allCases)!, at: random.int(below: state.marks.count))
                if TentsRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(state.marks.indices.allSatisfy { !state.board.trees[$0] || state.marks[$0] == .empty })
        })
        #expect(TentsBoard(rows: start.board.rows, rowClues: start.board.rowClues, columnClues: start.board.columnClues) == start.board)
    }

    @Test func movesAndVictory() throws {
        let start = TentsState(board: board)
        #expect(TentsRules.applying(TentsMove(.tent, at: 1), to: start) == nil, "árvore")
        #expect(TentsRules.applying(TentsMove(.tent, at: 9), to: start) == nil)
        #expect(TentsRules.applying(TentsMove(changes: []), to: start) == nil)
        #expect(TentsRules.applying(TentsMove(.empty, at: 0), to: start) == nil, "nada muda")
        #expect(TentsRules.applying(TentsMove(changes: [.init(cell: 0, mark: .tent), .init(cell: 0, mark: .grass)]), to: start) == nil)
        // Duas soluções: esta e a do espelho. Qualquer uma vale.
        for tents in [[0, 8], [2, 6]] {
            let end = try #require(TentsRules.applying(TentsMove(changes: tents.map { .init(cell: $0, mark: .tent) }), to: start))
            #expect(TentsRules.status(of: end) == .finished(.solved))
        }
        let wrong = TentsAnalysis(of: try #require(TentsState(board: board, marks: Array("A..AA....").compactMap(TentsMark.init))))
        #expect(wrong.touching == [0, 3, 4] && !wrong.isSolved)
        #expect(wrong.lines == [.satisfied, .tooMany, .pending, .tooMany, .tooMany, .pending])
        #expect(wrong.lonely.count == 1, "três barracas, duas árvores")
        let blocked = TentsAnalysis(of: try #require(TentsState(board: board, marks: Array("x.x.x....").compactMap(TentsMark.init))))
        #expect(blocked.blocked == [1] && blocked.lines[0] == .notEnoughRoom)
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(TentsBoard(rows: ["T."], rowClues: [0], columnClues: [0, 0]) == nil, "falta uma barraca")
        #expect(TentsBoard(rows: ["T.", "."], rowClues: [1, 0], columnClues: [0, 1]) == nil)
        #expect(TentsBoard(rows: ["Tx"], rowClues: [1], columnClues: [0, 1]) == nil)
        let state = try #require(TentsRules.applying(TentsMove(.tent, at: 0), to: TentsState(board: board)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(TentsState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        for (old, new) in [("\"A........\"", "\".A.......\""), ("\"A........\"", "\"A.......\""), ("\"A........\"", "\"B........\"")] {
            let broken = text.replacingOccurrences(of: old, with: new)
            #expect(broken != text)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(TentsState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct TentsHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: TentsOptions) throws {
        var state = try TentsRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = TentsRules.hint(for: state) {
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(TentsRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 300)
        }
        #expect(TentsRules.status(of: state) == .finished(.solved))
    }

    /// Marcas erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5), phrases: Set<String> = []
        for seed in UInt64(0)..<24 {
            var state = try TentsRules.newGame(options: TentsOptions(difficulty: TentsDifficulty.allCases[Int(seed % 3)]), seed: seed)
            for cell in state.marks.indices where random.chance(1, in: 5) {
                state = TentsRules.applying(TentsMove(random.chance(1, in: 3) ? .tent : .grass, at: cell), to: state) ?? state
            }
            var count = 0
            while let hint = TentsRules.hint(for: state) {
                phrases.insert(hint.explanation)
                state = try #require(TentsRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 300)
            }
            #expect(TentsRules.status(of: state) == .finished(.solved))
        }
        print("Barracas, frases das dicas:")
        for phrase in phrases.sorted() { print("•", phrase) }
    }

    @Test func noHintWithoutAUniqueSolution() {
        let board = TentsBoard(rows: [".T.", "...", ".T."], rowClues: [1, 0, 1], columnClues: [1, 0, 1])!
        #expect(TentsRules.hint(for: TentsState(board: board)) == nil)
    }
}
