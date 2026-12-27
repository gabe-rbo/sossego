import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import UndeadRules

/// Referência lenta e independente: anda casa por casa sobre o desenho em texto e experimenta todos os monstros.
private struct Reference {
    let grid: [[Character]]
    var monsters: [[Character]]

    init(_ board: UndeadBoard) {
        grid = board.rows.map(Array.init)
        monsters = grid
    }

    /// Quantos monstros se veem entrando por fora do tabuleiro nesta direção.
    func look(_ startRow: Int, _ startColumn: Int, _ startDown: Int, _ startRight: Int) -> Int {
        var (row, column, down, right) = (startRow, startColumn, startDown, startRight), hasTurned = false, seen = 0
        while grid.indices.contains(row), grid[0].indices.contains(column) {
            switch grid[row][column] {
            case "/": (down, right, hasTurned) = (-right, -down, true)
            case "\\": (down, right, hasTurned) = (right, down, true)
            default:
                let monster = monsters[row][column]
                if monster == "z" || monster == (hasTurned ? "g" : "v") { seen += 1 }
            }
            row += down
            column += right
        }
        return seen
    }

    /// Em cima da esquerda para a direita, à direita de cima para baixo, embaixo da direita para a esquerda, à esquerda de baixo para cima.
    func clues() -> [Int] {
        let rows = grid.count, columns = grid[0].count
        return (0..<columns).map { look(0, $0, 1, 0) } + (0..<rows).map { look($0, columns - 1, 0, -1) }
            + (0..<columns).reversed().map { look(rows - 1, $0, -1, 0) } + (0..<rows).reversed().map { look($0, 0, 0, 1) }
    }

    func totals() -> [Int] { ["g", "v", "z"].map { kind in monsters.joined().count { $0 == kind } } }

    /// Todas as respostas, uma letra por casa.
    static func solve(_ board: UndeadBoard) -> [String] {
        var reference = Reference(board), found: [String] = []
        let places = reference.grid.indices.flatMap { row in reference.grid[0].indices.map { (row, $0) } }.filter { reference.grid[$0][$1] == "." }
        func fill(_ index: Int) {
            guard index < places.count else {
                if reference.totals() == board.totals, reference.clues() == board.clues { found.append(String(reference.monsters.joined())) }
                return
            }
            for kind in ["g", "v", "z"] as [Character] {
                reference.monsters[places[index].0][places[index].1] = kind
                fill(index + 1)
            }
        }
        fill(0)
        return found
    }
}

private func text(_ board: UndeadBoard, _ marks: [UndeadMark]) -> String {
    String(zip(board.mirrors, marks).map { mirror, mark in
        mirror?.rawValue ?? mark.monster.map { Character(["g", "v", "z"][$0.rawValue]) } ?? "?"
    })
}

/// Um tabuleiro pequeno com as pistas de uma solução. Às vezes uma mente.
private func randomBoard(_ random: inout SeededGenerator) -> UndeadBoard {
    let size = GridSize(rows: 2 + random.int(below: 3), columns: 3)
    while true {
        guard let mirrors = UndeadGenerator.mirrors(size, random: &random), mirrors.count(where: { $0 == nil }) <= 7 else { continue }
        let rows = (0..<size.rows).map { row in String((0..<3).map { mirrors[row * 3 + $0]?.rawValue ?? "." }) }
        let count = mirrors.count { $0 == nil }
        var reference = Reference(UndeadBoard(rows: rows, clues: Array(repeating: 0, count: 2 * (size.rows + 3)), totals: [count, 0, 0])!)
        for row in 0..<size.rows { for column in 0..<3 where reference.grid[row][column] == "." { reference.monsters[row][column] = random.element(of: ["g", "v", "z"])! } }
        var clues = reference.clues()
        if random.chance(1, in: 4) { clues[random.int(below: clues.count)] = random.int(below: 3) }
        if let board = UndeadBoard(rows: rows, clues: clues, totals: reference.totals()) { return board }
    }
}

private let allOptions = UndeadSize.allCases.flatMap { size in
    UndeadDifficulty.allCases.map { UndeadOptions(size: size, difficulty: $0) }
}

@Suite struct UndeadSolverTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 4), counts = [0, 0, 0], used: [UndeadTechnique: Int] = [:]
        for _ in 0..<1500 {
            let board = randomBoard(&random), name = "\(board)", truth = Reference.solve(board)
            counts[min(2, truth.count)] += 1
            switch UndeadSolver.solutions(of: board) {
            case .impossible: #expect(truth.isEmpty, "\(name)")
            case .unique(let marks): #expect(truth == [text(board, marks)], "\(name)")
            case .multiple: #expect(truth.count > 1, "\(name)")
            case .unknown: Issue.record("\(name)")
            }
            #expect(UndeadSolver.uniqueSolution(of: board).map { text(board, $0) } == (truth.count == 1 ? truth[0] : nil), "\(name)")
            for step in UndeadSolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                for change in step.changes {
                    let allowed = Set(change.mark.monsters.map { Character(["g", "v", "z"][$0.rawValue]) })
                    #expect(truth.allSatisfy { allowed.contains(Array($0)[change.cell]) }, "\(name) \(step)")
                }
            }
            for difficulty in UndeadDifficulty.allCases {
                let undecided = UndeadSolver.undecided(board, upTo: difficulty)
                switch UndeadSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let marks): #expect(undecided == 0 && truth == [text(board, marks)], "\(name)")
                case .stuck: #expect(undecided ?? 0 > 0, "\(name)")
                case .contradiction: #expect(undecided == nil && truth.isEmpty, "\(name)")
                }
            }
        }
        print("Monstros, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 60 })
        #expect(UndeadTechnique.allCases.allSatisfy { used[$0, default: 0] >= 20 })
    }

    /// Em tabuleiros grandes, as pistas do gerador e a análise da tela concordam com quem anda casa por casa.
    @Test func bigBoardsMatchTheWalker() {
        var random = SeededGenerator(seed: 8), count = 0
        while count < 400 {
            let size = GridSize(rows: 3 + random.int(below: 6), columns: 3 + random.int(below: 6))
            guard let mirrors = UndeadGenerator.mirrors(size, random: &random) else { continue }
            count += 1
            let rows = (0..<size.rows).map { row in String((0..<size.columns).map { mirrors[row * size.columns + $0]?.rawValue ?? "." }) }
            let blank = UndeadBoard(rows: rows, clues: Array(repeating: 0, count: 2 * (size.rows + size.columns)), totals: [mirrors.count { $0 == nil }, 0, 0])!
            var reference = Reference(blank), marks = Array(repeating: UndeadMark.empty, count: size.count)
            for cell in mirrors.indices where mirrors[cell] == nil {
                let monster = random.element(of: UndeadMonster.allCases)!
                marks[cell] = UndeadMark(monster)
                reference.monsters[cell / size.columns][cell % size.columns] = ["g", "v", "z"][monster.rawValue]
            }
            let board = UndeadBoard(rows: rows, clues: reference.clues(), totals: reference.totals())!
            let analysis = UndeadAnalysis(of: UndeadState(board: board, marks: marks)!)
            #expect(analysis.isSolved && analysis.clues.allSatisfy { $0 == .satisfied }, "\(board)")
        }
    }
}

@Suite struct UndeadGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: UndeadOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try UndeadRules.newGame(options: options, seed: seed)
            let board = state.board, name = "\(board)"
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == UndeadState(board: board), "a partida começa sem marcas")
            #expect(try UndeadRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let marks) = UndeadSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(name)")
                continue
            }
            #expect(UndeadRules.status(of: UndeadState(board: board, marks: marks)!) == .finished(.solved))
            for difficulty in UndeadDifficulty.allCases {
                let outcome = UndeadSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(marks) : .stuck), "\(name)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try UndeadRules.newGame(options: UndeadOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["./...", "..../", "..\\./", "./\\.\\", ".//.\\"])
        #expect(board.clues == [3, 1, 1, 4, 5, 4, 2, 0, 0, 2, 0, 4, 0, 1, 3, 1, 5, 3, 3, 0] && board.totals == [5, 3, 7])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try UndeadRules.newGame(options: UndeadOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try UndeadRules.newGame(options: UndeadOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `UNDEAD_SAMPLES=100 scripts/jogos rules Undead generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["UNDEAD_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var used: [UndeadTechnique: Int] = [:], cells = 0, steps = 0
            let times = try (0..<samples).map { seed in
                var board: UndeadBoard?
                let time = try ContinuousClock().measure {
                    board = try UndeadRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                cells += board!.totals.reduce(0, +)
                for step in UndeadSolver.deduce(board!, upTo: .hard).steps {
                    used[step.technique, default: 0] += 1
                    steps += 1
                }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = UndeadTechnique.allCases.map { "\($0) \(String(format: "%.1f", Double(used[$0, default: 0]) / Double(samples)))" }.joined(separator: ", ")
            print("Monstros \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms; \(cells / samples) monstros, \(steps / samples) passos; \(techniques)")
        }
    }
}

@Suite struct UndeadRulesTests {
    private let rows = ["./.", "..."]

    @Test func followsTheRulesContract() throws {
        let start = try UndeadRules.newGame(options: UndeadOptions(), seed: 3)
        try checkRules(UndeadRules.self, seed: 3, choose: { state, random in
            while true {
                let move = UndeadMove(UndeadMark(bits: UInt8(1 + random.int(below: 7)))!, at: random.int(below: state.marks.count))
                if UndeadRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(UndeadState(board: state.board, marks: state.marks) == state)
        })
        #expect(UndeadBoard(rows: start.board.rows, clues: start.board.clues, totals: start.board.totals) == start.board)
    }

    @Test func sightlinesTurnAtMirrors() throws {
        let board = try #require(UndeadBoard(rows: rows, clues: Array(repeating: 0, count: 10), totals: [5, 0, 0]))
        // De cima da coluna do meio, o espelho manda o olhar para a esquerda.
        let line = try #require(board.sightlines.first { $0.clues.contains(1) })
        #expect(line.clues == [1, 9] && line.path == [1, 0])
        #expect(line.stops == [.init(cell: 0, isReflected: [true, false])])
        // Da direita da primeira fileira, ele manda para baixo.
        let other = try #require(board.sightlines.first { $0.clues.contains(3) })
        #expect(other.clues == [3, 6] && other.path == [2, 1, 4])
        #expect(other.stops == [.init(cell: 2, isReflected: [false, true]), .init(cell: 4, isReflected: [true, false])])
    }

    @Test func movesErrorsAndVictory() throws {
        // Fantasma, espelho, vampiro; zumbi, fantasma, vampiro.
        let board = try #require(UndeadBoard(rows: rows, clues: [1, 1, 2, 2, 2, 2, 0, 1, 2, 0], totals: [2, 2, 1]))
        let start = UndeadState(board: board)
        #expect(UndeadRules.applying(UndeadMove(changes: []), to: start) == nil)
        #expect(UndeadRules.applying(UndeadMove(.empty, at: 0), to: start) == nil, "nada muda")
        #expect(UndeadRules.applying(UndeadMove(UndeadMark(.ghost), at: 1), to: start) == nil, "é um espelho")
        #expect(UndeadRules.applying(UndeadMove(UndeadMark(.ghost), at: 6), to: start) == nil)
        let answer: [UndeadMonster?] = [.ghost, nil, .vampire, .zombie, .ghost, .vampire]
        let marks = answer.map { $0.map { UndeadMark($0) } ?? .empty }
        #expect(UndeadRules.status(of: UndeadState(board: board, marks: marks)!) == .finished(.solved))
        // Uma anotação não basta.
        var open = marks
        open[0] = UndeadMark(bits: 5)!
        #expect(UndeadRules.status(of: UndeadState(board: board, marks: open)!) == .playing)
        // Um vampiro no lugar do fantasma aparece direto na esquerda, onde não devia.
        var wrong = marks
        wrong[0] = UndeadMark(.vampire)
        let analysis = UndeadAnalysis(of: UndeadState(board: board, marks: wrong)!)
        #expect(analysis.clues[9] == .tooMany && analysis.clues[1] == .tooFew && !analysis.isSolved)
        #expect(analysis.placed == [1, 3, 1])
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        let zeros = Array(repeating: 0, count: 10)
        #expect(UndeadBoard(rows: ["./.", ".."], clues: zeros, totals: [4, 0, 0]) == nil)
        #expect(UndeadBoard(rows: ["./.", ".x."], clues: zeros, totals: [4, 0, 0]) == nil)
        #expect(UndeadBoard(rows: rows, clues: zeros, totals: [4, 0, 0]) == nil)
        #expect(UndeadBoard(rows: rows, clues: Array(repeating: 9, count: 10), totals: [5, 0, 0]) == nil)
        // Pela esquerda da fileira do meio, os três espelhos trariam o olhar de volta à casa do centro.
        let dozen = Array(repeating: 0, count: 12)
        #expect(UndeadBoard(rows: ["./\\", "../", "..."], clues: dozen, totals: [6, 0, 0]) == nil)
        #expect(UndeadBoard(rows: ["..\\", "../", "..."], clues: dozen, totals: [7, 0, 0]) != nil)

        let state = try #require(UndeadRules.applying(UndeadMove(UndeadMark(bits: 3)!, at: 4), to: UndeadState(board: UndeadBoard(rows: rows, clues: zeros, totals: [5, 0, 0])!)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(UndeadState.self, from: data) == state)
        let whole = String(decoding: data, as: UTF8.self)
        for new in ["\"77773\"", "\"777707\"", "\"737737\"", "\"77773a\""] {
            let broken = whole.replacingOccurrences(of: "\"777737\"", with: new)
            #expect(broken != whole)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(UndeadState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct UndeadHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: UndeadOptions) throws {
        var state = try UndeadRules.newGame(options: options, seed: 7), count = 0
        while let hint = UndeadRules.hint(for: state) {
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(UndeadRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 300)
        }
        #expect(UndeadRules.status(of: state) == .finished(.solved))
    }

    /// Marcas erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5), phrases: Set<String> = []
        for seed in UInt64(0)..<24 {
            var state = try UndeadRules.newGame(options: UndeadOptions(size: .small, difficulty: UndeadDifficulty.allCases[Int(seed % 3)]), seed: seed)
            for cell in state.marks.indices where random.chance(1, in: 5) {
                state = UndeadRules.applying(UndeadMove(UndeadMark(bits: UInt8(1 + random.int(below: 7)))!, at: cell), to: state) ?? state
            }
            var count = 0
            while let hint = UndeadRules.hint(for: state) {
                #expect(hint.move.changes.allSatisfy { $0.mark != state.marks[$0.cell] }, "a dica nunca repete o que já está marcado")
                phrases.insert(hint.explanation.replacing(/[0-9]+/, with: "N"))
                state = try #require(UndeadRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 300)
            }
            #expect(UndeadRules.status(of: state) == .finished(.solved))
        }
        print("Monstros, frases das dicas:")
        for phrase in phrases.sorted() { print("•", phrase) }
    }

    @Test func noHintWithoutAUniqueSolution() throws {
        // Dois monstros que ninguém distingue: o de um canto e o do outro, cada um visto por um lado só.
        let board = try #require(UndeadBoard(rows: [".."], clues: [1, 1, 1, 1, 1, 1], totals: [1, 1, 0]))
        #expect(UndeadRules.hint(for: UndeadState(board: board)) == nil)
    }
}
