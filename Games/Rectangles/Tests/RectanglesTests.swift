import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import RectanglesRules

/// Referência lenta e independente: põe na primeira casa livre todos os retângulos que começam nela.
private func bruteForce(_ board: RectanglesBoard, limit: Int = .max) -> [Set<RectanglesPiece>] {
    let (rows, columns) = (board.size.rows, board.size.columns)
    var grid = Array(repeating: false, count: rows * columns), pieces: Set<RectanglesPiece> = [], found: [Set<RectanglesPiece>] = []
    func fill() {
        guard found.count < limit else { return }
        guard let start = grid.firstIndex(of: false) else {
            found.append(pieces)
            return
        }
        for height in 1...(rows - start / columns) {
            for width in 1...(columns - start % columns) {
                let cells = (0..<height).flatMap { row in (0..<width).map { start + row * columns + $0 } }
                guard cells.allSatisfy({ !grid[$0] }), cells.compactMap({ board.numbers[$0] }) == [height * width] else { continue }
                let piece = RectanglesPiece(row: start / columns, column: start % columns, rows: height, columns: width)
                for cell in cells { grid[cell] = true }
                pieces.insert(piece)
                fill()
                pieces.remove(piece)
                for cell in cells { grid[cell] = false }
            }
        }
    }
    fill()
    return found
}

/// Uma divisão ao acaso por cortes, com um número em cada parte. Às vezes dois números trocam de valor.
private func randomBoard(_ random: inout SeededGenerator) -> RectanglesBoard {
    let size = GridSize(rows: 3 + random.int(below: 4), columns: 3 + random.int(below: 4))
    var pieces = [RectanglesPiece(row: 0, column: 0, rows: size.rows, columns: size.columns)], done: [RectanglesPiece] = []
    while let piece = pieces.popLast() {
        if piece.area < 3 || (piece.area < 9 && random.chance(1, in: 2)) {
            done.append(piece)
        } else if piece.columns == 1 || (piece.rows > 1 && random.chance(1, in: 2)) {
            let cut = 1 + random.int(below: piece.rows - 1)
            pieces.append(RectanglesPiece(row: piece.row, column: piece.column, rows: cut, columns: piece.columns))
            pieces.append(RectanglesPiece(row: piece.row + cut, column: piece.column, rows: piece.rows - cut, columns: piece.columns))
        } else {
            let cut = 1 + random.int(below: piece.columns - 1)
            pieces.append(RectanglesPiece(row: piece.row, column: piece.column, rows: piece.rows, columns: cut))
            pieces.append(RectanglesPiece(row: piece.row, column: piece.column + cut, rows: piece.rows, columns: piece.columns - cut))
        }
    }
    var numbers: [Int?] = Array(repeating: nil, count: size.count)
    for piece in done { numbers[size.index(random.element(of: piece.points)!)] = piece.area }
    if random.chance(1, in: 5) { numbers.swapAt(random.int(below: size.count), random.int(below: size.count)) }
    return RectanglesBoard(size: size, numbers: numbers)!
}

private func text(_ board: RectanglesBoard) -> String { "\(board.size.columns): \(board.numbers.map { $0 ?? 0 })" }

private let allOptions = RectanglesSize.allCases.flatMap { size in
    RectanglesDifficulty.allCases.map { RectanglesOptions(size: size, difficulty: $0) }
}

@Suite struct RectanglesSolverTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 4), counts = [0, 0, 0], used: [RectanglesTechnique: Int] = [:]
        for _ in 0..<3000 {
            let board = randomBoard(&random), name = text(board)
            let truth = bruteForce(board)
            counts[min(2, truth.count)] += 1
            let expected: RectanglesSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(RectanglesSolver.solutions(of: board) == expected, "\(name)")
            #expect(RectanglesSolver.uniqueSolution(of: board) == (truth.count == 1 ? truth[0] : nil), "\(name)")
            for step in RectanglesSolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                #expect(truth.allSatisfy { $0.contains(step.piece) }, "\(name) \(step)")
            }
            for difficulty in RectanglesDifficulty.allCases {
                let reach = RectanglesSolver.reach(board, upTo: difficulty)
                switch RectanglesSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let pieces): #expect(reach?.isComplete == true && truth == [pieces], "\(name)")
                case .stuck: #expect(reach?.isComplete == false, "\(name)")
                case .contradiction: #expect(reach == nil && truth.isEmpty, "\(name)")
                }
            }
            if let first = truth.first {
                #expect(RectanglesRules.status(of: RectanglesState(board: board, pieces: Array(first))!) == .finished(.solved))
            }
        }
        print("Retângulos, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 40 })
        #expect(RectanglesTechnique.allCases.allSatisfy { used[$0, default: 0] >= 20 })
    }
}

@Suite struct RectanglesGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: RectanglesOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try RectanglesRules.newGame(options: options, seed: seed)
            let board = state.board, name = text(board)
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state.pieces.isEmpty && !board.numbers.contains(1))
            #expect(try RectanglesRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let pieces) = RectanglesSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(name)")
                continue
            }
            if options.size == .small { #expect(bruteForce(board, limit: 2) == [pieces], "\(name)") }
            #expect(RectanglesRules.status(of: RectanglesState(board: board, pieces: Array(pieces))!) == .finished(.solved))
            for difficulty in RectanglesDifficulty.allCases {
                let outcome = RectanglesSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(pieces) : .stuck), "\(name)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try RectanglesRules.newGame(options: RectanglesOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.numbers.map { $0 ?? 0 } == [
            4, 0, 0, 0, 0, 0, 0, 0, 0, 10, 0, 0, 0, 0, 0, 0, 0, 10, 0, 8, 4, 0, 6, 0, 0,
            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 0, 0, 0, 0, 0, 3,
        ])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try RectanglesRules.newGame(options: RectanglesOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try RectanglesRules.newGame(options: RectanglesOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `RECTANGLES_SAMPLES=100 scripts/jogos rules Rectangles generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["RECTANGLES_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var used: [RectanglesTechnique: Int] = [:], numbers = 0
            let times = try (0..<samples).map { seed in
                var board: RectanglesBoard?
                let time = try ContinuousClock().measure {
                    board = try RectanglesRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                numbers += board!.numbers.count { $0 != nil }
                for step in RectanglesSolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = RectanglesTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Retângulos \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms, números \(numbers / samples); \(techniques)")
        }
    }
}

@Suite struct RectanglesRulesTests {
    private let board = RectanglesBoard(columns: 3, numbers: [2, 0, 3, 0, 4, 0, 0, 0, 0])!

    @Test func followsTheRulesContract() throws {
        let options = RectanglesOptions()
        let start = try RectanglesRules.newGame(options: options, seed: 3)
        try checkRules(RectanglesRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                func cell() -> GridPoint { state.board.size.point(random.int(below: state.board.size.count)) }
                let move: RectanglesMove = random.chance(1, in: 4)
                    ? .remove(random.element(of: state.pieces) ?? RectanglesPiece(from: cell(), to: cell()))
                    : .place(RectanglesPiece(from: cell(), to: cell()))
                if RectanglesRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(RectanglesState(board: state.board, pieces: state.pieces) == state, "sem sobreposição")
        })
    }

    @Test func movesAndVictory() throws {
        var state = RectanglesState(board: board)
        #expect(RectanglesRules.applying(.place(RectanglesPiece(row: 0, column: 0, rows: 4, columns: 1)), to: state) == nil)
        #expect(RectanglesRules.applying(.place(RectanglesPiece(row: 0, column: 0, rows: 0, columns: 1)), to: state) == nil)
        #expect(RectanglesRules.applying(.remove(RectanglesPiece(row: 0, column: 0, rows: 1, columns: 1)), to: state) == nil)
        let (top, right) = (RectanglesPiece(from: GridPoint(0, 1), to: GridPoint(0, 0)), RectanglesPiece(from: GridPoint(2, 2), to: GridPoint(0, 2)))
        let square = RectanglesPiece(from: GridPoint(1, 0), to: GridPoint(2, 1))
        for piece in [top, right] { state = try #require(RectanglesRules.applying(.place(piece), to: state)) }
        #expect(RectanglesAnalysis(of: state).pieces == [.right, .right] && RectanglesAnalysis(of: state).freeCount == 4)
        #expect(RectanglesRules.applying(.place(top), to: state) == nil, "já está lá")
        let done = try #require(RectanglesRules.applying(.place(square), to: state))
        #expect(RectanglesRules.status(of: done) == .finished(.solved))
        // Um retângulo novo tira os que ele cobre.
        let all = try #require(RectanglesRules.applying(.place(RectanglesPiece(row: 0, column: 0, rows: 3, columns: 3)), to: done))
        #expect(all.pieces.count == 1 && RectanglesAnalysis(of: all).pieces == [.manyNumbers])
        let small = try #require(RectanglesState(board: board, pieces: [
            RectanglesPiece(row: 0, column: 0, rows: 1, columns: 1), RectanglesPiece(row: 2, column: 0, rows: 1, columns: 1),
        ]))
        #expect(RectanglesAnalysis(of: small).pieces == [.wrongArea, .noNumber])
        #expect(try #require(RectanglesRules.applying(.remove(small.pieces[0]), to: small)).pieces.count == 1)
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(RectanglesBoard(columns: 2, numbers: [3, 0, 0, 0]) == nil, "a soma não bate")
        #expect(RectanglesBoard(columns: 2, numbers: [3, 0, 0]) == nil)
        #expect(RectanglesBoard(columns: 0, numbers: []) == nil)
        let state = try #require(RectanglesRules.applying(.place(RectanglesPiece(row: 0, column: 0, rows: 1, columns: 2)), to: RectanglesState(board: board)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(RectanglesState.self, from: data) == state)
        let save = String(decoding: data, as: UTF8.self)
        for new in ["[[0,0,1,4]]", "[[0,0,1]]", "[[0,0,1,2],[0,1,1,1]]", "[[0,0,-1,2]]", "[[9000000000000000000,0,1,2]]"] {
            let broken = save.replacingOccurrences(of: "[[0,0,1,2]]", with: new)
            #expect(broken != save)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(RectanglesState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct RectanglesHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: RectanglesOptions) throws {
        var state = try RectanglesRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = RectanglesRules.hint(for: state) {
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(RectanglesRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 200)
        }
        #expect(RectanglesRules.status(of: state) == .finished(.solved))
    }

    /// Retângulos errados não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5)
        for seed in UInt64(0)..<24 {
            var state = try RectanglesRules.newGame(options: RectanglesOptions(difficulty: RectanglesDifficulty.allCases[Int(seed % 3)]), seed: seed)
            for _ in 0..<8 {
                let cells = (0..<2).map { _ in state.board.size.point(random.int(below: 49)) }
                state = RectanglesRules.applying(.place(RectanglesPiece(from: cells[0], to: cells[1])), to: state) ?? state
            }
            var count = 0
            while let hint = RectanglesRules.hint(for: state) {
                state = try #require(RectanglesRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 200)
            }
            #expect(RectanglesRules.status(of: state) == .finished(.solved))
        }
    }

    @Test func noHintWithoutAUniqueSolution() {
        let board = RectanglesBoard(columns: 2, numbers: [2, 0, 0, 2])!
        #expect(bruteForce(board).count == 2)
        #expect(RectanglesRules.hint(for: RectanglesState(board: board)) == nil)
    }
}
