import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import PalisadeRules

/// Referência lenta e independente: lista todas as divisões possíveis e só depois olha os números.
private struct EveryDivision {
    let size: GridSize
    let regionSize: Int
    /// A região de cada casa.
    private(set) var divisions: [[Int]] = []

    init(rows: Int, columns: Int, regionSize: Int) {
        size = GridSize(rows: rows, columns: columns)
        self.regionSize = regionSize
        fill(Array(repeating: -1, count: rows * columns), region: 0)
    }

    private mutating func fill(_ owner: [Int], region: Int) {
        guard let start = owner.firstIndex(of: -1) else {
            divisions.append(owner)
            return
        }
        // Todas as formas de `regionSize` casas livres que incluem a primeira casa livre.
        var shapes: Set<Set<Int>> = [[start]]
        for _ in 1..<regionSize {
            shapes = Set(shapes.flatMap { shape in
                shape.flatMap { size.neighbors(of: size.point($0)).map(size.index) }
                    .filter { owner[$0] == -1 && !shape.contains($0) }.map { shape.union([$0]) }
            })
        }
        for shape in shapes {
            var next = owner
            for cell in shape { next[cell] = region }
            fill(next, region: region + 1)
        }
    }

    /// Quantos lados de cada casa dão para outra região ou para fora.
    func fenceCounts(_ division: [Int]) -> [Int] {
        size.points.map { cell in
            4 - size.neighbors(of: cell).count { division[size.index($0)] == division[size.index(cell)] }
        }
    }

    func solutions(of board: PalisadeBoard) -> [Set<Int>] {
        divisions.filter { division in zip(board.clues, fenceCounts(division)).allSatisfy { $0 == nil || $0 == $1 } }
            .map { fences($0, board) }
    }

    func fences(_ division: [Int], _ board: PalisadeBoard) -> Set<Int> {
        Set((0..<board.edgeCount).filter { edge in
            guard let (a, b) = board.cells(beside: edge) else { return true }
            return division[size.index(a)] != division[size.index(b)]
        })
    }
}

private let allOptions = PalisadeSize.allCases.flatMap { size in
    PalisadeDifficulty.allCases.map { PalisadeOptions(size: size, difficulty: $0) }
}

private func solved(_ board: PalisadeBoard, _ fences: Set<Int>) -> PalisadeState {
    PalisadeState(board: board, marks: (0..<board.edgeCount).map { fences.contains($0) ? .fence : .empty })!
}

@Suite struct PalisadeSolverTests {
    @Test func matchesTheReference() {
        let shapes = [
            EveryDivision(rows: 3, columns: 4, regionSize: 3), EveryDivision(rows: 4, columns: 4, regionSize: 4),
            EveryDivision(rows: 4, columns: 4, regionSize: 2), EveryDivision(rows: 4, columns: 5, regionSize: 5),
            EveryDivision(rows: 3, columns: 6, regionSize: 6), EveryDivision(rows: 5, columns: 5, regionSize: 5),
        ]
        // Quantidades conhecidas: 36 maneiras de pôr dominós em 4 × 4, 117 de dividi-lo em quatro tetraminós e 4006 de
        // dividir 5 × 5 em cinco pentaminós.
        #expect(shapes[2].divisions.count == 36 && shapes[1].divisions.count == 117 && shapes[5].divisions.count == 4006)
        var random = SeededGenerator(seed: 4), counts = [0, 0, 0], used: [PalisadeTechnique: Int] = [:]
        for round in 0..<720 {
            let every = shapes[round % shapes.count]
            let truth = every.fenceCounts(random.element(of: every.divisions)!), shown = 3 + random.int(below: 8)
            let clues = truth.map { number -> Int? in
                guard random.chance(shown, in: 10) else { return nil }
                return random.chance(1, in: 60) ? random.int(below: 5) : number
            }
            let board = PalisadeBoard(size: every.size, regionSize: every.regionSize, clues: clues)!
            let solutions = every.solutions(of: board)
            counts[min(2, solutions.count)] += 1
            let expected: PalisadeSolver.Solutions = solutions.isEmpty ? .impossible : solutions.count == 1 ? .unique(solutions[0]) : .multiple
            #expect(PalisadeSolver.solutions(of: board) == expected, "\(board.rows)")
            #expect(PalisadeSolver.uniqueSolution(of: board) == (solutions.count == 1 ? solutions[0] : nil), "\(board.rows)")

            for step in PalisadeSolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                for change in step.changes {
                    #expect(solutions.allSatisfy { $0.contains(change.edge) == (change.mark == .fence) }, "\(board.rows) \(step)")
                }
            }
            for difficulty in PalisadeDifficulty.allCases {
                let undecided = PalisadeSolver.undecided(board, upTo: difficulty)
                switch PalisadeSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let fences): #expect(undecided == [] && solutions == [fences], "\(board.rows)")
                case .stuck: #expect(undecided?.isEmpty == false, "\(board.rows)")
                case .contradiction: #expect(undecided == nil && solutions.isEmpty, "\(board.rows)")
                }
            }
            if let first = solutions.first { #expect(PalisadeRules.status(of: solved(board, first)) == .finished(.solved)) }
        }
        print("Cercas, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 40 })
        #expect(PalisadeTechnique.allCases.allSatisfy { used[$0, default: 0] >= 40 })
    }
}

@Suite struct PalisadeGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: PalisadeOptions) throws {
        let every = options.size == .small ? EveryDivision(rows: 5, columns: 5, regionSize: 5) : nil
        for seed in UInt64(0)..<4 {
            let state = try PalisadeRules.newGame(options: options, seed: seed)
            let board = state.board
            #expect(board.size.rows == options.size.rawValue && board.regionSize == options.size.rawValue)
            #expect(state == PalisadeState(board: board), "a partida começa só com a borda")
            #expect(try PalisadeRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let fences) = PalisadeSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(board.rows)")
                continue
            }
            if let every { #expect(every.solutions(of: board) == [fences]) }
            #expect(PalisadeRules.status(of: solved(board, fences)) == .finished(.solved))
            for difficulty in PalisadeDifficulty.allCases {
                let outcome = PalisadeSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(fences) : .stuck), "\(board.rows)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try PalisadeRules.newGame(options: PalisadeOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == [".....", "2....", ".2.12", ".1...", "2...."])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let options = PalisadeOptions(size: .medium, difficulty: .easy)
        let boards = try (UInt64(0)..<20).map { try PalisadeRules.newGame(options: options, seed: $0).board }
        #expect(Set(boards).count == 20)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try PalisadeRules.newGame(options: PalisadeOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `PALISADE_SAMPLES=100 scripts/jogos rules Palisade generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["PALISADE_SAMPLES"].flatMap(Int.init) ?? 4
        for options in allOptions {
            var clues = 0, used: [PalisadeTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var board: PalisadeBoard?
                let time = try ContinuousClock().measure {
                    board = try PalisadeRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                clues += board!.clues.count { $0 != nil }
                for step in PalisadeSolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = PalisadeTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Cercas \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms, números \(clues / samples); \(techniques)")
        }
    }
}

@Suite struct PalisadeRulesTests {
    private let board = PalisadeBoard(rows: ["3.", ".."], regionSize: 2)!

    @Test func followsTheRulesContract() throws {
        let options = PalisadeOptions(size: .small, difficulty: .easy)
        let start = try PalisadeRules.newGame(options: options, seed: 3)
        try checkRules(PalisadeRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                let move = PalisadeMove(random.element(of: PalisadeMark.allCases)!, at: random.int(below: state.marks.count))
                if PalisadeRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(state.marks.indices.allSatisfy { state.board.cells(beside: $0) != nil || state.marks[$0] == .fence })
        })
        #expect(PalisadeBoard(rows: start.board.rows, regionSize: 5) == start.board)
    }

    @Test func movesAndVictory() throws {
        let across = board.edge(from: GridPoint(1, 0), .right)!, right = board.edge(from: GridPoint(1, 1), .right)!
        let down = board.edge(from: GridPoint(0, 1), .down)!
        let start = PalisadeState(board: board)
        #expect(start.marks.count { $0 == .fence } == 8)
        #expect(PalisadeRules.applying(PalisadeMove(.empty, at: 0), to: start) == nil, "borda")
        #expect(PalisadeRules.applying(PalisadeMove(changes: []), to: start) == nil)
        #expect(PalisadeRules.applying(PalisadeMove(.empty, at: across), to: start) == nil, "nada muda")
        #expect(PalisadeRules.applying(PalisadeMove(changes: [.init(edge: across, mark: .fence), .init(edge: across, mark: .open)]), to: start) == nil)
        #expect(PalisadeRules.applying(PalisadeMove(.fence, at: 99), to: start) == nil)

        let half = try #require(PalisadeRules.applying(PalisadeMove(.fence, at: across), to: start))
        var analysis = PalisadeAnalysis(of: half)
        #expect(analysis.clues == [GridPoint(0, 0): .satisfied] && !analysis.isSolved && analysis.finishedAreas.isEmpty)
        let done = try #require(PalisadeRules.applying(PalisadeMove(.fence, at: right), to: half))
        analysis = PalisadeAnalysis(of: done)
        #expect(analysis.isSolved && analysis.finishedAreas.count == 2)
        // Uma cerca a mais prende uma casa sozinha.
        let extra = try #require(PalisadeRules.applying(PalisadeMove(.fence, at: down), to: done))
        analysis = PalisadeAnalysis(of: extra)
        #expect(!analysis.isSolved && analysis.wrongAreas == [[GridPoint(0, 0)], [GridPoint(0, 1)]])
        #expect(analysis.clues[GridPoint(0, 0)] == .tooMany)
    }

    /// Uma cerca que não separa nada impede a vitória.
    @Test func looseFenceIsNotASolution() {
        let board = PalisadeBoard(rows: ["..", ".."], regionSize: 4)!
        #expect(PalisadeAnalysis(of: PalisadeState(board: board)).isSolved)
        let loose = PalisadeRules.applying(PalisadeMove(.fence, at: board.edge(from: GridPoint(0, 1), .down)!), to: PalisadeState(board: board))!
        #expect(!PalisadeAnalysis(of: loose).isSolved)
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(PalisadeBoard(rows: ["...", "..."], regionSize: 4) == nil, "as regiões não cabem")
        #expect(PalisadeBoard(rows: ["5.", ".."], regionSize: 2) == nil)
        #expect(PalisadeBoard(rows: ["..", "."], regionSize: 2) == nil)
        let state = PalisadeState(board: board)
        #expect(PalisadeState(board: board, marks: Array(repeating: .empty, count: board.edgeCount)) == nil, "sem borda")
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(PalisadeState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        let broken = text.replacingOccurrences(of: "\"regionSize\":2", with: "\"regionSize\":3")
        #expect(broken != text)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(PalisadeState.self, from: Data(broken.utf8)) }
    }
}

@Suite struct PalisadeHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: PalisadeOptions) throws {
        var state = try PalisadeRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = PalisadeRules.hint(for: state) {
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(PalisadeRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 400)
        }
        #expect(PalisadeRules.status(of: state) == .finished(.solved))
    }

    /// Marcas erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5), phrases: Set<String> = []
        for seed in UInt64(0)..<30 {
            let options = PalisadeOptions(size: .small, difficulty: PalisadeDifficulty.allCases[Int(seed % 3)])
            var state = try PalisadeRules.newGame(options: options, seed: seed)
            for edge in state.marks.indices where random.chance(1, in: 4) {
                state = PalisadeRules.applying(PalisadeMove(random.chance(1, in: 2) ? .fence : .open, at: edge), to: state) ?? state
            }
            var count = 0
            while let hint = PalisadeRules.hint(for: state) {
                phrases.insert(hint.explanation)
                state = try #require(PalisadeRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 400)
            }
            #expect(PalisadeRules.status(of: state) == .finished(.solved))
        }
        print("Cercas, frases das dicas:")
        for phrase in phrases.sorted() { print("•", phrase) }
    }

    @Test func noHintWithoutAUniqueSolution() {
        #expect(PalisadeRules.hint(for: PalisadeState(board: PalisadeBoard(rows: ["..", ".."], regionSize: 2)!)) == nil)
    }
}
