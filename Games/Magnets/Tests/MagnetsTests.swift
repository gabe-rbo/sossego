import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import MagnetsRules

/// Referência lenta e independente: experimenta as três possibilidades de cada peça e confere tudo no fim.
private func bruteForce(_ board: MagnetsBoard) -> [[MagnetsMark]] {
    let rows = board.size.rows, columns = board.size.columns
    var charge = Array(repeating: Array(repeating: 0, count: columns), count: rows), marks: [MagnetsMark] = [], found: [[MagnetsMark]] = []
    func isValid() -> Bool {
        for row in 0..<rows {
            for column in 0..<columns where charge[row][column] != 0 {
                if row + 1 < rows && charge[row + 1][column] == charge[row][column] { return false }
                if column + 1 < columns && charge[row][column + 1] == charge[row][column] { return false }
            }
        }
        for (clues, sign) in [(board.plus, 1), (board.minus, -1)] {
            for row in 0..<rows { if let clue = clues[row], charge[row].count(where: { $0 == sign }) != clue { return false } }
            for column in 0..<columns {
                if let clue = clues[rows + column], charge.count(where: { $0[column] == sign }) != clue { return false }
            }
        }
        return true
    }
    func fill() {
        guard marks.count < board.tiles.count else {
            if isValid() { found.append(marks) }
            return
        }
        let tile = board.tiles[marks.count]
        for (mark, sign) in [(MagnetsMark.neutral, 0), (.forward, 1), (.backward, -1)] {
            charge[tile.first / columns][tile.first % columns] = sign
            charge[tile.second / columns][tile.second % columns] = -sign
            marks.append(mark)
            fill()
            marks.removeLast()
        }
    }
    fill()
    return found
}

/// Um tabuleiro pequeno com as contas de uma solução. Algumas se escondem e, às vezes, uma mente.
private func randomBoard(_ random: inout SeededGenerator) -> MagnetsBoard {
    let size = GridSize(rows: 3 + random.int(below: 2), columns: 4), partner = MagnetsGenerator.tiling(size, random: &random)
    var charge = Array(repeating: 0, count: size.count)
    for cell in random.shuffled(charge.indices) where partner[cell] > cell && random.chance(3, in: 4) {
        let sign = random.chance(1, in: 2) ? 1 : -1
        func isFree(_ cell: Int, _ sign: Int) -> Bool { size.neighbors(of: size.point(cell)).allSatisfy { charge[size.index($0)] != sign } }
        if isFree(cell, sign), isFree(partner[cell], -sign) { (charge[cell], charge[partner[cell]]) = (sign, -sign) }
    }
    let hidden = random.int(below: 4)
    func clues(_ sign: Int) -> [Int?] {
        let rows = (0..<size.rows).map { row in (0..<size.columns).count { charge[row * size.columns + $0] == sign } }
        let columns = (0..<size.columns).map { column in (0..<size.rows).count { charge[$0 * size.columns + column] == sign } }
        return (rows + columns).map { random.chance(hidden, in: 8) ? nil : $0 }
    }
    var plus = clues(1), minus = clues(-1)
    if random.chance(1, in: 5) { plus[random.int(below: plus.count)] = random.int(below: 3) }
    if random.chance(1, in: 5) { minus[random.int(below: minus.count)] = random.int(below: 3) }
    return MagnetsBoard(size: size, partner: partner, plus: plus, minus: minus)!
}

private let allOptions = MagnetsSize.allCases.flatMap { size in
    MagnetsDifficulty.allCases.map { MagnetsOptions(size: size, difficulty: $0) }
}

private func solved(_ board: MagnetsBoard, _ marks: [MagnetsMark]) -> MagnetsState { MagnetsState(board: board, marks: marks)! }

@Suite struct MagnetsSolverTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 4), counts = [0, 0, 0], used: [MagnetsTechnique: Int] = [:]
        for _ in 0..<900 {
            let board = randomBoard(&random)
            let name = "\(board)"
            let truth = bruteForce(board)
            counts[min(2, truth.count)] += 1
            let expected: MagnetsSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(MagnetsSolver.solutions(of: board) == expected, "\(name)")
            #expect(MagnetsSolver.uniqueSolution(of: board) == (truth.count == 1 ? truth[0] : nil), "\(name)")
            for step in MagnetsSolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                for change in step.changes {
                    let isTrue = truth.allSatisfy { change.mark == .charged ? $0[change.tile] != .neutral : $0[change.tile] == change.mark }
                    #expect(isTrue, "\(name) \(step)")
                }
            }
            for difficulty in MagnetsDifficulty.allCases {
                let undecided = MagnetsSolver.undecided(board, upTo: difficulty)
                switch MagnetsSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let marks): #expect(undecided == 0 && truth == [marks], "\(name)")
                case .stuck: #expect(undecided ?? 0 > 0, "\(name)")
                case .contradiction: #expect(undecided == nil && truth.isEmpty, "\(name)")
                }
            }
            if let first = truth.first { #expect(MagnetsRules.status(of: solved(board, first)) == .finished(.solved)) }
        }
        print("Ímãs, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 40 })
        #expect(MagnetsTechnique.allCases.allSatisfy { used[$0, default: 0] >= ($0 == .refuted ? 10 : 20) })
    }
}

@Suite struct MagnetsGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: MagnetsOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try MagnetsRules.newGame(options: options, seed: seed)
            let board = state.board, name = "\(board)"
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == MagnetsState(board: board), "a partida começa sem marcas")
            #expect(try MagnetsRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let marks) = MagnetsSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(name)")
                continue
            }
            #expect(MagnetsRules.status(of: solved(board, marks)) == .finished(.solved))
            for difficulty in MagnetsDifficulty.allCases {
                let outcome = MagnetsSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(marks) : .stuck), "\(name)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try MagnetsRules.newGame(options: MagnetsOptions(size: .medium, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["^^<>^<>^", "vv^^v<>v", "<>vv<><>", "<>^^^<>^", "<>vvv<>v", "<><><><>", "<>^^^^^^", "<>vvvvvv"])
        let clues = [board.plus, board.minus].map { $0.map { $0.map(String.init) ?? "." }.joined() }
        #expect(clues == ["322132.21.233213", "22.2222230142214"])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try MagnetsRules.newGame(options: MagnetsOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try MagnetsRules.newGame(options: MagnetsOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `MAGNETS_SAMPLES=100 scripts/jogos rules Magnets generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["MAGNETS_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var used: [MagnetsTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var board: MagnetsBoard?
                let time = try ContinuousClock().measure {
                    board = try MagnetsRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                for step in MagnetsSolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = MagnetsTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Ímãs \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms; \(techniques)")
        }
    }
}

@Suite struct MagnetsRulesTests {
    // + − / × ×, com a conta de `−` da primeira linha escondida.
    private let board = MagnetsBoard(rows: ["<>", "<>"], plus: [1, 0, 1, 0], minus: [nil, 0, 0, 1])!

    @Test func followsTheRulesContract() throws {
        let options = MagnetsOptions()
        let start = try MagnetsRules.newGame(options: options, seed: 3)
        try checkRules(MagnetsRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                let move = MagnetsMove(random.element(of: MagnetsMark.allCases)!, on: random.int(below: state.marks.count))
                if MagnetsRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(MagnetsState(board: state.board, marks: state.marks) == state)
        })
        #expect(MagnetsBoard(rows: start.board.rows, plus: start.board.plus, minus: start.board.minus) == start.board)
    }

    @Test func movesAndVictory() throws {
        let start = MagnetsState(board: board)
        #expect(MagnetsRules.applying(MagnetsMove(.neutral, on: 2), to: start) == nil)
        #expect(MagnetsRules.applying(MagnetsMove(changes: []), to: start) == nil)
        #expect(MagnetsRules.applying(MagnetsMove(.empty, on: 1), to: start) == nil, "nada muda")
        #expect(MagnetsAnalysis(of: start).magnetCount == 0)
        // Peças vazias valem como neutras, mas uma anotação de ímã ainda pede resposta.
        #expect(MagnetsRules.status(of: MagnetsState(board: board, marks: [.forward, .empty])!) == .finished(.solved))
        #expect(MagnetsRules.status(of: MagnetsState(board: board, marks: [.forward, .neutral])!) == .finished(.solved))
        #expect(MagnetsRules.status(of: MagnetsState(board: board, marks: [.forward, .charged])!) == .playing)
        let wrong = MagnetsAnalysis(of: MagnetsState(board: board, marks: [.backward, .backward])!)
        #expect(wrong.touching == [0, 1, 2, 3] && wrong.plus == [.satisfied, .tooMany, .notEnoughRoom, .tooMany] && !wrong.isSolved)
        #expect(wrong.minus == [.pending, .tooMany, .tooMany, .notEnoughRoom])
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        let none = [Int?](repeating: nil, count: 4)
        #expect(MagnetsBoard(rows: ["<>", "<<"], plus: none, minus: none) == nil)
        #expect(MagnetsBoard(rows: ["><", "<>"], plus: none, minus: none) == nil)
        #expect(MagnetsBoard(rows: ["<>", "<>"], plus: [3, nil, nil, nil], minus: none) == nil)
        #expect(MagnetsBoard(rows: ["<>", "<>"], plus: [nil], minus: none) == nil)
        let state = try #require(MagnetsRules.applying(MagnetsMove(.charged, on: 1), to: MagnetsState(board: board)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(MagnetsState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        for new in ["\".?.\"", "\"o?\""] {
            let broken = text.replacingOccurrences(of: "\".?\"", with: new)
            #expect(broken != text)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(MagnetsState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct MagnetsHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: MagnetsOptions) throws {
        var state = try MagnetsRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = MagnetsRules.hint(for: state) {
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(MagnetsRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 300)
        }
        #expect(MagnetsRules.status(of: state) == .finished(.solved))
    }

    /// Marcas erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5), phrases: Set<String> = []
        for seed in UInt64(0)..<24 {
            var state = try MagnetsRules.newGame(options: MagnetsOptions(difficulty: MagnetsDifficulty.allCases[Int(seed % 3)]), seed: seed)
            for tile in state.marks.indices where random.chance(1, in: 5) {
                state = MagnetsRules.applying(MagnetsMove(random.element(of: MagnetsMark.allCases)!, on: tile), to: state) ?? state
            }
            var count = 0
            while let hint = MagnetsRules.hint(for: state) {
                // A dica nunca repete o que já está marcado.
                #expect(hint.move.changes.allSatisfy { $0.mark != state.marks[$0.tile] })
                phrases.insert(hint.explanation)
                state = try #require(MagnetsRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 300)
            }
            #expect(MagnetsRules.status(of: state) == .finished(.solved))
        }
        print("Ímãs, frases das dicas:")
        for phrase in phrases.sorted() { print("•", phrase) }
    }

    @Test func noHintWithoutAUniqueSolution() {
        let board = MagnetsBoard(rows: ["<>", "<>"], plus: [nil, nil, nil, nil], minus: [nil, nil, nil, nil])!
        #expect(MagnetsRules.hint(for: MagnetsState(board: board)) == nil)
    }
}
