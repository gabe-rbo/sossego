import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import TracksRules

/// Referência lenta e independente: anda da entrada até a saída por todos os caminhos sem repetição sem estourar os números, e confere tudo no fim.
private func bruteForce(_ board: TracksBoard, limit: Int = .max) -> [Set<Int>] {
    let rows = board.size.rows, columns = board.size.columns
    let shapes: [Character: Set<String>] = ["─": ["L", "R"], "│": ["U", "D"], "┌": ["D", "R"], "┐": ["D", "L"], "└": ["U", "R"], "┘": ["U", "L"]]
    let printed = board.rows.map(Array.init), back = ["L": "R", "R": "L", "U": "D", "D": "U"]
    let steps = [("L", 0, -1), ("R", 0, 1), ("U", -1, 0), ("D", 1, 0)]
    var sides: [[Int]: Set<String>] = [:], found: [Set<Int>] = []
    func walk(_ row: Int, _ column: Int, from side: String) {
        guard found.count < limit else { return }
        guard sides.keys.count(where: { $0[0] == row }) < board.rowClues[row],
              sides.keys.count(where: { $0[1] == column }) < board.columnClues[column] else { return }
        for (name, down, right) in steps where name != side {
            sides[[row, column]] = [side, name]
            let (nextRow, nextColumn) = (row + down, column + right)
            if row == 0, column == board.exitColumn, name == "U" { check() }
            if (0..<rows).contains(nextRow), (0..<columns).contains(nextColumn), sides[[nextRow, nextColumn]] == nil {
                walk(nextRow, nextColumn, from: back[name]!)
            }
            sides[[row, column]] = nil
        }
    }
    func check() {
        guard (0..<rows).allSatisfy({ row in sides.keys.count { $0[0] == row } == board.rowClues[row] }),
              (0..<columns).allSatisfy({ column in sides.keys.count { $0[1] == column } == board.columnClues[column] }),
              (0..<rows).allSatisfy({ row in (0..<columns).allSatisfy { printed[row][$0] == "." || shapes[printed[row][$0]] == sides[[row, $0]] } })
        else { return }
        // Passagens para a direita e depois para baixo, como no tabuleiro.
        found.append(Set(sides.flatMap { cell, names -> [Int] in
            (names.contains("R") ? [cell[0] * (columns - 1) + cell[1]] : [])
                + (names.contains("D") ? [rows * (columns - 1) + cell[0] * columns + cell[1]] : [])
        }))
    }
    walk(board.entryRow, 0, from: "L")
    return found
}

/// Um caminho ao acaso em um tabuleiro pequeno, com alguns trechos à vista. Às vezes os números mentem.
private func randomBoard(_ random: inout SeededGenerator) -> TracksBoard {
    let size = GridSize(rows: 3 + random.int(below: 2), columns: 3 + random.int(below: 2))
    while true {
        let entry = GridPoint(random.int(below: size.rows), 0), exit = GridPoint(0, random.int(below: size.columns))
        var path = [entry]
        while path.last != exit || random.chance(1, in: 2) {
            guard let next = random.element(of: size.neighbors(of: path.last!).filter { !path.contains($0) }) else { break }
            path.append(next)
        }
        guard path.last == exit else { continue }
        let route = [GridPoint(entry.row, -1)] + path + [GridPoint(-1, exit.column)]
        var givens: [TracksPiece?] = Array(repeating: nil, count: size.count)
        for (index, cell) in path.enumerated() where random.chance(1, in: 8) {
            givens[size.index(cell)] = TracksPiece(Set(GridDirection.allCases.filter { [route[index], route[index + 2]].contains(cell.moved($0)) }))
        }
        var rows = (0..<size.rows).map { row in path.count { $0.row == row } }
        if random.chance(1, in: 6), size.rows <= size.columns { rows = random.shuffled(rows) }
        return TracksBoard(
            size: size, rowClues: rows, columnClues: (0..<size.columns).map { column in path.count { $0.column == column } },
            entryRow: entry.row, exitColumn: exit.column, givens: givens)!
    }
}

private func text(_ board: TracksBoard) -> String {
    "\(board.rows) \(board.rowClues) \(board.columnClues) \(board.entryRow) \(board.exitColumn)"
}

private let allOptions = TracksSize.allCases.flatMap { size in
    TracksDifficulty.allCases.map { TracksOptions(size: size, difficulty: $0) }
}

private func solved(_ board: TracksBoard, _ tracks: Set<Int>) -> TracksState {
    let moves = tracks.sorted().filter { TracksState(board: board).marks[$0] != .track }.map { TracksMove.Change(place: $0, mark: .track) }
    return TracksRules.applying(TracksMove(changes: moves), to: TracksState(board: board)) ?? TracksState(board: board)
}

@Suite struct TracksSolverTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 4), counts = [0, 0, 0], used: [TracksTechnique: Int] = [:]
        for _ in 0..<5000 {
            let board = randomBoard(&random)
            let name = text(board)
            let truth = bruteForce(board)
            counts[min(2, truth.count)] += 1
            let expected: TracksSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(TracksSolver.solutions(of: board) == expected, "\(name)")
            #expect(TracksSolver.uniqueSolution(of: board) == (truth.count == 1 ? truth[0] : nil), "\(name)")
            for step in TracksSolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                for change in step.changes {
                    #expect(truth.allSatisfy { solution in
                        change.place < board.edgeCount
                            ? solution.contains(change.place) == (change.mark == .track)
                            : solved(board, solution).directions(at: board.size.point(change.place - board.edgeCount)).isEmpty
                                == (change.mark == .blocked)
                    }, "\(name) \(step)")
                }
            }
            for difficulty in TracksDifficulty.allCases {
                let undecided = TracksSolver.undecided(board, upTo: difficulty)
                switch TracksSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let tracks): #expect(undecided == 0 && truth == [tracks], "\(name)")
                case .stuck: #expect(undecided ?? 0 > 0, "\(name)")
                case .contradiction: #expect(undecided == nil && truth.isEmpty, "\(name)")
                }
            }
            if let first = truth.first { #expect(TracksRules.status(of: solved(board, first)) == .finished(.solved)) }
        }
        print("Trilhos, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 40 })
        #expect(TracksTechnique.allCases.allSatisfy { used[$0, default: 0] >= ([.refuted, .earlyArrival, .lineLastOne].contains($0) ? 10 : 20) })
    }
}

@Suite struct TracksGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: TracksOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try TracksRules.newGame(options: options, seed: seed)
            let board = state.board, name = text(board)
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(!(board.rowClues + board.columnClues).contains(0), "fileira vazia: \(name)")
            #expect(state == TracksState(board: board), "a partida começa só com os trechos impressos")
            #expect(try TracksRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let tracks) = TracksSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(name)")
                continue
            }
            if options.size == .small { #expect(bruteForce(board, limit: 2) == [tracks], "\(name)") }
            #expect(TracksRules.status(of: solved(board, tracks)) == .finished(.solved))
            for difficulty in TracksDifficulty.allCases {
                let outcome = TracksSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(tracks) : .stuck), "\(name)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try TracksRules.newGame(options: TracksOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["......", "......", "......", "......", "....┌.", "......"])
        #expect(board.rowClues == [2, 2, 1, 3, 6, 4])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try TracksRules.newGame(options: TracksOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try TracksRules.newGame(options: TracksOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `TRACKS_SAMPLES=100 scripts/jogos rules Tracks generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["TRACKS_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var used: [TracksTechnique: Int] = [:], missing: [Double] = []
            let times = try (0..<samples).map { seed in
                var board: TracksBoard?
                let time = try ContinuousClock().measure {
                    board = try TracksRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                let total = Double(TracksSolver.uniqueSolution(of: board!)!.count)
                missing.append(1 - Double(TracksState(board: board!).marks[..<board!.edgeCount].count { $0 == .track }) / total)
                for step in TracksSolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = TracksTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Trilhos \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms; trilhos por construir: mínimo \(Int(missing.min()! * 100))%,",
                  "média \(Int(missing.reduce(0, +) / Double(samples) * 100))%; \(techniques)")
        }
    }
}

@Suite struct TracksRulesTests {
    /// Entra na segunda linha, sobe pela terceira coluna e sai por cima dela.
    private let board = TracksBoard(rows: ["...", ".─.", "..."], rowClues: [1, 3, 0], columnClues: [1, 1, 2], entryRow: 1, exitColumn: 2)!

    @Test func followsTheRulesContract() throws {
        let options = TracksOptions()
        let start = try TracksRules.newGame(options: options, seed: 3)
        try checkRules(TracksRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                let move = TracksMove(random.element(of: TracksMark.allCases)!, at: random.int(below: state.marks.count))
                if TracksRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(TracksState(board: state.board, marks: state.marks) == state)
        })
        let board = start.board
        #expect(TracksBoard(
            rows: board.rows, rowClues: board.rowClues, columnClues: board.columnClues,
            entryRow: board.entryRow, exitColumn: board.exitColumn) == board)
    }

    @Test func edgesAreNumberedBothWays() {
        for edge in 0..<board.edgeCount {
            let (a, b) = board.ends(of: edge)
            #expect(GridDirection.allCases.contains { board.edge(from: a, $0) == edge && a.moved($0) == b })
            #expect(GridDirection.allCases.contains { board.edge(from: b, $0) == edge && b.moved($0) == a })
        }
        #expect(board.edgeCount == 12 && board.edges(around: GridPoint(1, 1)).count == 4)
    }

    @Test func movesAndVictory() throws {
        let start = TracksState(board: board)
        let given = board.edge(from: GridPoint(1, 1), .left)!, up = board.edge(from: GridPoint(1, 2), .up)!
        #expect(start.marks[given] == .track)
        #expect(TracksRules.applying(TracksMove(.empty, at: given), to: start) == nil, "impresso")
        #expect(TracksRules.applying(TracksMove(.blocked, at: start.place(ofCell: GridPoint(1, 1))), to: start) == nil, "impresso")
        #expect(TracksRules.applying(TracksMove(changes: []), to: start) == nil)
        #expect(TracksRules.applying(TracksMove(.track, at: start.marks.count), to: start) == nil)
        #expect(TracksAnalysis(of: start).trackCount == 4, "as três da linha e a da saída")
        let end = try #require(TracksRules.applying(TracksMove(.track, at: up), to: start))
        #expect(TracksRules.status(of: end) == .finished(.solved))
        // Um trilho a mais impede a vitória.
        let extra = try #require(TracksRules.applying(TracksMove(.track, at: board.edge(from: GridPoint(2, 0), .right)!), to: end))
        #expect(!TracksAnalysis(of: extra).isSolved && TracksAnalysis(of: extra).lines[2] == .tooMany)
    }

    @Test func showsKnotsAndLoops() throws {
        let blank = TracksBoard(rows: ["...", "...", "..."], rowClues: [3, 3, 1], columnClues: [1, 3, 3], entryRow: 2, exitColumn: 0)!
        var state = TracksState(board: blank)
        let corner = GridPoint(0, 1)
        let square = [blank.edge(from: corner, .right)!, blank.edge(from: corner, .down)!,
                      blank.edge(from: GridPoint(1, 2), .left)!, blank.edge(from: GridPoint(1, 2), .up)!]
        state = try #require(TracksRules.applying(TracksMove(changes: square.map { .init(place: $0, mark: .track) }), to: state))
        #expect(TracksAnalysis(of: state).loops == [GridPoint(0, 1), GridPoint(0, 2), GridPoint(1, 1), GridPoint(1, 2)])
        #expect(TracksAnalysis(of: state).knots.isEmpty)
        state = try #require(TracksRules.applying(TracksMove(.track, at: blank.edge(from: corner, .left)!), to: state))
        #expect(TracksAnalysis(of: state).knots == [corner])
        state = try #require(TracksRules.applying(TracksMove(.blocked, at: state.place(ofCell: GridPoint(1, 2))), to: state))
        #expect(TracksAnalysis(of: state).knots == [corner, GridPoint(1, 2)])
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        func make(_ rows: [String], _ rowClues: [Int], _ columnClues: [Int]) -> TracksBoard? {
            TracksBoard(rows: rows, rowClues: rowClues, columnClues: columnClues, entryRow: 1, exitColumn: 1)
        }
        #expect(make(["..", ".."], [1, 2], [1, 2]) != nil)
        #expect(make(["..", ".."], [1, 2], [1, 1]) == nil, "as somas não batem")
        #expect(make(["..", "──"], [1, 2], [1, 2]) == nil, "sai pela borda errada")
        #expect(make(["..", "│."], [1, 2], [1, 2]) == nil, "não recebe a entrada")
        #expect(make([".│", "─│"], [1, 2], [1, 2]) == nil, "os trechos não encaixam")
        #expect(make([".│", "─?"], [1, 2], [1, 2]) == nil)
        #expect(make([".│", "─┘"], [1, 2], [1, 2]) != nil)
        let state = try #require(TracksRules.applying(TracksMove(.blocked, at: 0), to: TracksState(board: board)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(TracksState.self, from: data) == state)
        let save = String(decoding: data, as: UTF8.self), marks = String(state.marks.map(\.rawValue))
        for new in [String(marks.dropLast()), String(repeating: ".", count: marks.count), "?" + marks.dropFirst()] {
            let broken = save.replacingOccurrences(of: marks, with: new)
            #expect(broken != save)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(TracksState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct TracksHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: TracksOptions) throws {
        var state = try TracksRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = TracksRules.hint(for: state) {
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            // Uma passagem fechada só aparece no desenho entre casas que ainda podem receber trilho.
            for change in hint.move.changes where change.place < state.board.edgeCount && change.mark == .blocked {
                let (a, b) = state.board.ends(of: change.place)
                for cell in [a, b] {
                    #expect(state.directions(at: cell).count < 2 && state.marks[state.place(ofCell: cell)] != .blocked, "\(hint)")
                }
            }
            state = try #require(TracksRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 400)
        }
        #expect(TracksRules.status(of: state) == .finished(.solved))
    }

    /// Marcas erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5), phrases: Set<String> = []
        for seed in UInt64(0)..<24 {
            var state = try TracksRules.newGame(options: TracksOptions(difficulty: TracksDifficulty.allCases[Int(seed % 3)]), seed: seed)
            for place in state.marks.indices where random.chance(1, in: 5) {
                state = TracksRules.applying(TracksMove(random.chance(1, in: 2) ? .track : .blocked, at: place), to: state) ?? state
            }
            var count = 0
            while let hint = TracksRules.hint(for: state) {
                phrases.insert(hint.explanation)
                state = try #require(TracksRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 400)
            }
            #expect(TracksRules.status(of: state) == .finished(.solved))
        }
        print("Trilhos, frases das dicas:")
        for phrase in phrases.sorted() { print("•", phrase) }
    }

    @Test func noHintWithoutAUniqueSolution() {
        // Duas voltas possíveis em torno do meio.
        let board = TracksBoard(rows: ["...", "...", "..."], rowClues: [2, 2, 3], columnClues: [2, 2, 3], entryRow: 2, exitColumn: 2)!
        #expect(bruteForce(board).count != 1)
        #expect(TracksRules.hint(for: TracksState(board: board)) == nil)
    }
}
