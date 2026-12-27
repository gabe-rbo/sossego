import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import DominosaRules

/// Referência lenta e independente: cobre a primeira casa livre, deitado ou em pé, sem repetir dominó.
private func bruteForce(_ board: DominosaBoard, limit: Int = .max) -> [Set<Int>] {
    let rows = board.size.rows, columns = board.size.columns
    var isFree = Array(repeating: true, count: rows * columns), used: Set<[Int]> = [], placed: Set<Int> = [], found: [Set<Int>] = []
    func cover() {
        guard found.count < limit else { return }
        guard let cell = isFree.firstIndex(of: true) else {
            found.append(placed)
            return
        }
        // O mesmo índice do tabuleiro: primeiro os deitados, depois os em pé.
        for (fits, other, place) in [
            (cell % columns < columns - 1, cell + 1, cell / columns * (columns - 1) + cell % columns),
            (cell / columns < rows - 1, cell + columns, rows * (columns - 1) + cell),
        ] where fits && isFree[other] {
            let pair = [board.numbers[cell], board.numbers[other]].sorted()
            guard used.insert(pair).inserted else { continue }
            (isFree[cell], isFree[other]) = (false, false)
            placed.insert(place)
            cover()
            placed.remove(place)
            (isFree[cell], isFree[other]) = (true, true)
            used.remove(pair)
        }
    }
    cover()
    return found
}

/// Um jogo pequeno espalhado ao acaso. Às vezes dois números trocam de lugar, e pode não haver solução.
private func randomBoard(_ random: inout SeededGenerator) -> DominosaBoard {
    let highest = 2 + random.int(below: 3), columns = highest + 2, count = (highest + 1) * columns
    var numbers: [Int] = Array(repeating: -1, count: count)
    let pairs = random.shuffled((0...highest).flatMap { low in (low...highest).map { random.shuffled([low, $0]) } })
    // Um lado é sempre par: todas as peças deitadas ou todas em pé.
    let tiles = columns % 2 == 0
        ? stride(from: 0, to: count, by: 2).map { [$0, $0 + 1] }
        : (0..<count).filter { $0 / columns % 2 == 0 }.map { [$0, $0 + columns] }
    for (tile, pair) in zip(tiles, pairs) { for (cell, number) in zip(tile, pair) { numbers[cell] = number } }
    for _ in 0..<random.int(below: 3) { numbers.swapAt(random.int(below: count), random.int(below: count)) }
    return DominosaBoard(highest: highest, numbers: numbers)!
}

private let allOptions = DominosaSize.allCases.flatMap { size in
    DominosaDifficulty.allCases.map { DominosaOptions(size: size, difficulty: $0) }
}

private func solved(_ board: DominosaBoard, _ places: Set<Int>) -> DominosaState {
    DominosaState(board: board, marks: (0..<board.placeCount).map { places.contains($0) ? .domino : .empty })!
}

@Suite struct DominosaSolverTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 4), counts = [0, 0, 0], used: [DominosaTechnique: Int] = [:]
        for _ in 0..<2000 {
            let board = randomBoard(&random)
            let name = "\(board.rows)"
            let truth = bruteForce(board)
            counts[min(2, truth.count)] += 1
            let expected: DominosaSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(DominosaSolver.solutions(of: board) == expected, "\(name)")
            #expect(DominosaSolver.uniqueSolution(of: board) == (truth.count == 1 ? truth[0] : nil), "\(name)")
            for step in DominosaSolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                for change in step.changes {
                    #expect(truth.allSatisfy { solution in
                        solution.contains(change.place) == (change.mark == .domino)
                    }, "\(name) \(step)")
                }
            }
            for difficulty in DominosaDifficulty.allCases {
                let undecided = DominosaSolver.undecided(board, upTo: difficulty)
                switch DominosaSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let places): #expect(undecided == 0 && truth == [places], "\(name)")
                case .stuck: #expect(undecided ?? 0 > 0, "\(name)")
                case .contradiction: #expect(undecided == nil && truth.isEmpty, "\(name)")
                }
            }
            if let first = truth.first { #expect(DominosaRules.status(of: solved(board, first)) == .finished(.solved)) }
        }
        print("Dominó escondido, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 40 })
        #expect(DominosaTechnique.allCases.allSatisfy { used[$0, default: 0] >= ($0 == .refuted ? 10 : 20) })
    }
}

@Suite struct DominosaGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: DominosaOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try DominosaRules.newGame(options: options, seed: seed)
            let board = state.board, name = "\(board.rows)"
            #expect(board.highest == options.size.rawValue)
            // O jogo completo: cada número aparece uma vez com cada outro e duas consigo mesmo.
            #expect((0...board.highest).allSatisfy { number in board.numbers.count { $0 == number } == board.highest + 2 })
            #expect(state == DominosaState(board: board), "a partida começa vazia")
            #expect(try DominosaRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let places) = DominosaSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(name)")
                continue
            }
            if options.size != .large { #expect(bruteForce(board, limit: 2) == [places], "\(name)") }
            #expect(DominosaRules.status(of: solved(board, places)) == .finished(.solved))
            for difficulty in DominosaDifficulty.allCases {
                let outcome = DominosaSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(places) : .stuck), "\(name)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try DominosaRules.newGame(options: DominosaOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["3235005", "4401425", "0033150", "3242421", "3112442", "1505351"])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try DominosaRules.newGame(options: DominosaOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try DominosaRules.newGame(options: DominosaOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `DOMINOSA_SAMPLES=100 scripts/jogos rules Dominosa generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["DOMINOSA_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var used: [DominosaTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var board: DominosaBoard?
                let time = try ContinuousClock().measure {
                    board = try DominosaRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                for step in DominosaSolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = DominosaTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Dominó escondido \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms; \(techniques)")
        }
    }
}

@Suite struct DominosaRulesTests {
    private let board = DominosaBoard(rows: ["001", "110"])!

    @Test func followsTheRulesContract() throws {
        let options = DominosaOptions()
        let start = try DominosaRules.newGame(options: options, seed: 3)
        try checkRules(DominosaRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                let move = DominosaMove(random.element(of: DominosaMark.allCases)!, at: random.int(below: state.marks.count))
                if DominosaRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(DominosaState(board: state.board, marks: state.marks) == state)
        })
        #expect(DominosaBoard(rows: start.board.rows) == start.board)
    }

    @Test func placesAreNumberedBothWays() {
        for place in 0..<board.placeCount {
            let (a, b) = (board.cells(of: place)[0], board.cells(of: place)[1])
            #expect(GridDirection.allCases.contains { board.place(from: a, $0) == place && a.moved($0) == b })
            #expect(GridDirection.allCases.contains { board.place(from: b, $0) == place && b.moved($0) == a })
        }
        #expect(board.placeCount == 7 && board.places(around: GridPoint(0, 1)).count == 3)
    }

    @Test func movesAndVictory() throws {
        // Deitados: 0-0 e 0-1 em cima, 1-1 e 1-0 embaixo. Em pé: 0-1, 0-1 e 1-0.
        let start = DominosaState(board: board)
        #expect(board.pairs.map(\.title) == ["0-0", "0-1", "1-1"])
        #expect(DominosaRules.applying(DominosaMove(changes: []), to: start) == nil)
        #expect(DominosaRules.applying(DominosaMove(.domino, at: 7), to: start) == nil)
        #expect(DominosaRules.applying(DominosaMove(.empty, at: 1), to: start) == nil, "nada muda")
        let one = try #require(DominosaRules.applying(DominosaMove(.domino, at: 0), to: start))
        #expect(DominosaRules.applying(DominosaMove(.domino, at: 1), to: one) == nil, "cobriria outro dominó")
        #expect(one.domino(at: GridPoint(0, 1)) == 0 && one.domino(at: GridPoint(0, 2)) == nil)
        // Trocar um dominó por outro em uma jogada só é permitido.
        #expect(DominosaRules.applying(
            DominosaMove(changes: [.init(place: 0, mark: .empty), .init(place: 1, mark: .domino)]), to: one) != nil)
        let end = try #require(DominosaRules.applying(
            DominosaMove(changes: [.init(place: 2, mark: .domino), .init(place: 6, mark: .domino)]), to: one))
        #expect(DominosaRules.status(of: end) == .finished(.solved))
        let twice = DominosaAnalysis(of: solved(board, [4, 5, 6]))
        #expect(twice.repeated == [4, 5, 6] && !twice.isSolved && twice.dominoCount == 3)
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(DominosaBoard(rows: ["001", "11"]) == nil)
        #expect(DominosaBoard(rows: ["002", "110"]) == nil, "não existe 2 no jogo de 0 a 1")
        #expect(DominosaBoard(rows: ["0a1", "110"]) == nil)
        let state = solved(board, [0])
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(DominosaState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        for new in ["\"##.....\"", "\"#.....\"", "\"#.....?\""] {
            let broken = text.replacingOccurrences(of: "\"#......\"", with: new)
            #expect(broken != text)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(DominosaState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct DominosaHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: DominosaOptions) throws {
        var state = try DominosaRules.newGame(options: options, seed: 7)
        var count = 0
        while let hint = DominosaRules.hint(for: state) {
            if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
            // Uma anotação só aparece no desenho entre casas ainda sem dominó.
            for change in hint.move.changes where change.mark == .blocked {
                #expect(state.board.cells(of: change.place).allSatisfy { state.domino(at: $0) == nil }, "\(hint)")
            }
            state = try #require(DominosaRules.applying(hint.move, to: state), "\(hint)")
            count += 1
            try #require(count < 400)
        }
        #expect(DominosaRules.status(of: state) == .finished(.solved))
    }

    /// Marcas erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5), phrases: Set<String> = []
        for seed in UInt64(0)..<24 {
            var state = try DominosaRules.newGame(options: DominosaOptions(difficulty: DominosaDifficulty.allCases[Int(seed % 3)]), seed: seed)
            for place in state.marks.indices where random.chance(1, in: 5) {
                state = DominosaRules.applying(DominosaMove(random.chance(1, in: 2) ? .domino : .blocked, at: place), to: state) ?? state
            }
            var count = 0
            while let hint = DominosaRules.hint(for: state) {
                phrases.insert(hint.explanation)
                state = try #require(DominosaRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 400)
            }
            #expect(DominosaRules.status(of: state) == .finished(.solved))
        }
        print("Dominó escondido, frases das dicas:")
        for phrase in phrases.sorted() { print("•", phrase) }
    }

    @Test func noHintWithoutAUniqueSolution() {
        let board = DominosaBoard(rows: ["0011", "2200", "1122"])!
        #expect(bruteForce(board).count != 1)
        #expect(DominosaRules.hint(for: DominosaState(board: board)) == nil)
    }
}
