import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import FillingRules

/// Referência lenta e independente: recorta o tabuleiro em todos os grupos possíveis de casas ligadas, um de cada vez.
private func bruteForce(_ board: FillingBoard) -> [[Int]] {
    let rows = board.size.rows, columns = board.size.columns, count = rows * columns
    func around(_ cell: Int) -> [Int] {
        var result: [Int] = []
        if cell % columns > 0 { result.append(cell - 1) }
        if cell % columns < columns - 1 { result.append(cell + 1) }
        if cell >= columns { result.append(cell - columns) }
        if cell < count - columns { result.append(cell + columns) }
        return result
    }
    var sizes = Array(repeating: 0, count: count), found: [[Int]] = []
    func cut() {
        guard let start = sizes.firstIndex(of: 0) else {
            found.append(sizes)
            return
        }
        // Todos os grupos ligados que contêm a primeira casa livre, sem repetir.
        var seen: Set<Set<Int>> = [[start]], queue: [Set<Int>] = [[start]]
        while let group = queue.popLast() {
            let size = group.count
            if group.allSatisfy({ board.givens[$0] == 0 || board.givens[$0] == size }),
               !group.contains(where: { cell in around(cell).contains { sizes[$0] == size } }) {
                for cell in group { sizes[cell] = size }
                cut()
                for cell in group { sizes[cell] = 0 }
            }
            guard size < 9 else { continue }
            for cell in Set(group.flatMap(around)).subtracting(group) where sizes[cell] == 0 {
                let bigger = group.union([cell])
                if seen.insert(bigger).inserted { queue.append(bigger) }
            }
        }
    }
    cut()
    return found
}

/// Um tabuleiro pequeno com algumas casas de uma solução. Às vezes uma delas mente.
private func randomBoard(_ random: inout SeededGenerator) -> FillingBoard {
    let size = GridSize(rows: 3, columns: 3 + random.int(below: 2))
    while true {
        // Junta casas vizinhas ao acaso e fica com o desenho se não há empate entre vizinhas.
        var group = Array(0..<size.count)
        for _ in 0..<4 + random.int(below: 5) {
            let cell = random.int(below: size.count)
            let next = size.index(random.element(of: size.neighbors(of: size.point(cell)))!)
            let old = group[next]
            for index in group.indices where group[index] == old { group[index] = group[cell] }
        }
        var numbers = group.map { owner in group.count { $0 == owner } }
        guard numbers.allSatisfy({ $0 <= 9 }), size.points.allSatisfy({ cell in
            size.neighbors(of: cell).allSatisfy {
                numbers[size.index($0)] != numbers[size.index(cell)] || group[size.index($0)] == group[size.index(cell)]
            }
        }) else { continue }
        for cell in numbers.indices where !random.chance(4, in: 10) { numbers[cell] = 0 }
        if random.chance(1, in: 5) { numbers[random.int(below: size.count)] = 1 + random.int(below: 5) }
        return FillingBoard(size: size, givens: numbers)!
    }
}

private let allOptions = FillingSize.allCases.flatMap { size in
    FillingDifficulty.allCases.map { FillingOptions(size: size, difficulty: $0) }
}

private func solved(_ board: FillingBoard, _ values: [Int]) -> FillingState { FillingState(board: board, values: values)! }

@Suite struct FillingSolverTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 4), counts = [0, 0, 0], used: [FillingTechnique: Int] = [:]
        for _ in 0..<1200 {
            let board = randomBoard(&random)
            let name = "\(board.rows)"
            let truth = bruteForce(board)
            counts[min(2, truth.count)] += 1
            let expected: FillingSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(FillingSolver.solutions(of: board) == expected, "\(name)")
            #expect(FillingSolver.uniqueSolution(of: board) == (truth.count == 1 ? truth[0] : nil), "\(name)")
            for step in FillingSolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                #expect(truth.allSatisfy { $0[step.cell] == step.number }, "\(name) \(step)")
            }
            for difficulty in FillingDifficulty.allCases {
                let undecided = FillingSolver.undecided(board, upTo: difficulty)
                switch FillingSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let values): #expect(undecided == 0 && truth == [values], "\(name)")
                case .stuck: #expect(undecided ?? 0 > 0, "\(name)")
                case .contradiction: #expect(undecided == nil && truth.isEmpty, "\(name)")
                }
            }
            if let first = truth.first { #expect(FillingRules.status(of: solved(board, first)) == .finished(.solved)) }
        }
        print("Regiões numeradas, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 40 })
        #expect(FillingTechnique.allCases.allSatisfy { used[$0, default: 0] >= ($0 == .onlySurvivor ? 10 : 20) })
    }
}

@Suite struct FillingGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: FillingOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try FillingRules.newGame(options: options, seed: seed)
            let board = state.board, name = "\(board.rows)"
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == FillingState(board: board), "a partida começa só com os números impressos")
            #expect(state.values.count { $0 == 0 } * 5 >= state.values.count * 2, "começa quase pronta: \(name)")
            #expect(try FillingRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let values) = FillingSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(name)")
                continue
            }
            #expect(FillingRules.status(of: solved(board, values)) == .finished(.solved))
            for difficulty in FillingDifficulty.allCases {
                let outcome = FillingSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(values) : .stuck), "\(name)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try FillingRules.newGame(options: FillingOptions(size: .medium, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["...85...", ".44..881", ".44...8.", "5.2.7...", ".9..48..", "...96..7", "93.6....", ".9.168.."])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try FillingRules.newGame(options: FillingOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try FillingRules.newGame(options: FillingOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `FILLING_SAMPLES=100 scripts/jogos rules Filling generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["FILLING_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var used: [FillingTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var board: FillingBoard?
                let time = try ContinuousClock().measure {
                    board = try FillingRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                for step in FillingSolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = FillingTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Regiões numeradas \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms; \(techniques)")
        }
    }
}

@Suite struct FillingRulesTests {
    private let board = FillingBoard(rows: ["2.1", "..3"])!

    @Test func followsTheRulesContract() throws {
        let options = FillingOptions()
        let start = try FillingRules.newGame(options: options, seed: 3)
        try checkRules(FillingRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                let move = FillingMove(random.int(below: 10), at: random.int(below: state.values.count))
                if FillingRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(FillingState(board: state.board, values: state.values) == state)
        })
        #expect(FillingBoard(rows: start.board.rows) == start.board)
    }

    @Test func movesAndVictory() throws {
        let start = FillingState(board: board)
        #expect(FillingRules.applying(FillingMove(3, at: 0), to: start) == nil, "impressa")
        #expect(FillingRules.applying(FillingMove(3, at: 6), to: start) == nil)
        #expect(FillingRules.applying(FillingMove(10, at: 1), to: start) == nil)
        #expect(FillingRules.applying(FillingMove(changes: []), to: start) == nil)
        #expect(FillingRules.applying(FillingMove(0, at: 1), to: start) == nil, "nada muda")
        // 2 2 1 / 3 3 3
        let end = try #require(FillingRules.applying(
            FillingMove(changes: [.init(cell: 1, number: 2), .init(cell: 3, number: 3), .init(cell: 4, number: 3)]), to: start))
        #expect(FillingRules.status(of: end) == .finished(.solved))
        #expect(FillingAnalysis(of: start).status == [.growing, nil, .complete, nil, nil, .growing])
        // 2 2 1 / 2 . 3: o 2 passou da conta. Depois, 2 1 1 / 1 . 3: o 2 ficou preso, e o 1 também passou.
        #expect(FillingAnalysis(of: solved(board, [2, 2, 1, 2, 0, 3])).status == [.tooBig, .tooBig, .complete, .tooBig, nil, .growing])
        #expect(FillingAnalysis(of: solved(board, [2, 1, 1, 1, 0, 3])).status == [.closed, .tooBig, .tooBig, .complete, nil, .growing])
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(FillingBoard(rows: ["2.1", ".3"]) == nil)
        #expect(FillingBoard(rows: ["2.1", "0.3"]) == nil)
        #expect(FillingBoard(rows: ["2.1", "x.3"]) == nil)
        let state = try #require(FillingRules.applying(FillingMove(3, at: 4), to: FillingState(board: board)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(FillingState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        for new in ["\"3.1.33\"", "\"2.1.3\"", "\"201.33\""] {
            let broken = text.replacingOccurrences(of: "\"2.1.33\"", with: new)
            #expect(broken != text)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(FillingState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct FillingHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: FillingOptions) throws {
        var state = try FillingRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = FillingRules.hint(for: state) {
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            state = try #require(FillingRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 300)
        }
        #expect(FillingRules.status(of: state) == .finished(.solved))
    }

    /// Números errados não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5), phrases: Set<String> = []
        for seed in UInt64(0)..<24 {
            var state = try FillingRules.newGame(options: FillingOptions(difficulty: FillingDifficulty.allCases[Int(seed % 3)]), seed: seed)
            for cell in state.values.indices where random.chance(1, in: 5) {
                state = FillingRules.applying(FillingMove(1 + random.int(below: 6), at: cell), to: state) ?? state
            }
            var count = 0
            while let hint = FillingRules.hint(for: state) {
                phrases.insert(hint.explanation)
                if hint.reason == .deduction(.onlyExit) {
                    // Toda casa vazia em volta da região é a da jogada ou está marcada com ×, e nenhuma delas serviria.
                    let around = Set(hint.evidence.flatMap { state.board.neighbors[$0] }).filter { state.values[$0] == 0 }
                    #expect(around == Set(hint.closedExits + [hint.move.changes[0].cell]))
                    for cell in hint.closedExits {
                        var values = state.values
                        values[cell] = hint.move.changes[0].number
                        let region = FillingRegion.all(in: values, state.board.neighbors).first { $0.cells.contains(cell) }!
                        #expect(region.cells.count > region.number)
                    }
                }
                state = try #require(FillingRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 300)
            }
            #expect(FillingRules.status(of: state) == .finished(.solved))
        }
        print("Regiões numeradas, frases das dicas:")
        for phrase in phrases.sorted() { print("•", phrase) }
    }

    @Test func noHintWithoutAUniqueSolution() {
        let board = FillingBoard(rows: ["...", "...", "..."])!
        #expect(FillingRules.hint(for: FillingState(board: board)) == nil)
    }
}
