import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import SignpostRules

/// Referência lenta e independente: anda do 1 em diante, uma casa por vez, e só olha a direção e os números impressos.
private enum BruteForce {
    static func points(_ arrow: Int, _ a: GridPoint, _ b: GridPoint) -> Bool {
        let (rows, columns) = (b.row - a.row, b.column - a.column)
        return switch arrow {
        case 0: columns == 0 && rows < 0
        case 1: columns > 0 && rows == -columns
        case 2: rows == 0 && columns > 0
        case 3: rows > 0 && rows == columns
        case 4: columns == 0 && rows > 0
        case 5: rows > 0 && columns == -rows
        case 6: rows == 0 && columns < 0
        default: rows < 0 && rows == columns
        }
    }

    static func solutions(of board: SignpostBoard, limit: Int = .max) -> [[Int?]] {
        let size = board.size
        var found: [[Int?]] = [], next: [Int?] = Array(repeating: nil, count: board.count), used = Set<Int>()
        func walk(_ cell: Int, _ number: Int) {
            guard found.count < limit, board.numbers[cell].map({ $0 == number }) ?? !board.numbers.contains(number) else { return }
            used.insert(cell)
            if number == board.count {
                found.append(next)
            } else if let arrow = board.arrows[cell] {
                for other in next.indices where !used.contains(other) && points(arrow.rawValue, size.point(cell), size.point(other)) {
                    next[cell] = other
                    walk(other, number + 1)
                    next[cell] = nil
                }
            }
            used.remove(cell)
        }
        walk(board.numbers.firstIndex(of: 1)!, 1)
        return found
    }
}

/// Um caminho ao acaso em um papel pequeno, com alguns números. Às vezes um número ou uma seta mente.
private func randomBoard(_ random: inout SeededGenerator) -> SignpostBoard {
    let size = GridSize(rows: 3, columns: 3 + random.int(below: 3))
    while true {
        var path = [random.int(below: size.count)]
        while let next = random.element(of: (0..<size.count).filter { cell in
            !path.contains(cell) && SignpostArrow(from: size.point(path.last!), to: size.point(cell)) != nil
        }) { path.append(next) }
        guard path.count == size.count else { continue }
        var arrows: [SignpostArrow?] = Array(repeating: nil, count: size.count), numbers: [Int?] = Array(repeating: nil, count: size.count)
        let shown = random.int(below: 4)
        for (place, cell) in path.enumerated() {
            if place + 1 < path.count { arrows[cell] = SignpostArrow(from: size.point(cell), to: size.point(path[place + 1])) }
            if place == 0 || place + 1 == path.count || random.chance(shown, in: 10) { numbers[cell] = place + 1 }
        }
        if random.chance(1, in: 8) { arrows[path[random.int(below: path.count - 1)]] = random.element(of: SignpostArrow.allCases) }
        return SignpostBoard(size: size, arrows: arrows, numbers: numbers)!
    }
}

private let allOptions = SignpostSize.allCases.flatMap { size in
    SignpostDifficulty.allCases.map { SignpostOptions(size: size, difficulty: $0) }
}

@Suite struct SignpostSolverTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 6), counts = [0, 0, 0], used: [SignpostTechnique: Int] = [:]
        for _ in 0..<6000 {
            let board = randomBoard(&random)
            let truth = BruteForce.solutions(of: board)
            counts[min(2, truth.count)] += 1
            let name = "\(board.rows) \(board.numbers.map { $0 ?? 0 })"
            let expected: SignpostSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(SignpostSolver.solutions(of: board) == expected, "\(name)")
            #expect(SignpostSolver.uniqueSolution(of: board) == (truth.count == 1 ? truth[0] : nil), "\(name)")
            for step in SignpostSolver.deduce(board, upTo: .hard).steps {
                used[step.technique, default: 0] += 1
                #expect(truth.allSatisfy { $0[step.from] == step.to }, "\(name) \(step)")
            }
            for difficulty in SignpostDifficulty.allCases {
                let undecided = SignpostSolver.undecided(board, upTo: difficulty)
                switch SignpostSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let next): #expect(undecided == 0 && truth == [next], "\(name)")
                case .stuck: #expect(undecided ?? 0 > 0, "\(name)")
                case .contradiction: #expect(undecided == nil && truth.isEmpty, "\(name)")
                }
            }
            if let first = truth.first {
                #expect(SignpostRules.status(of: SignpostState(board: board, next: first)!) == .finished(.solved))
            }
        }
        print("Setas, 0/1/2+ soluções:", counts, used.map { "\($0.key) \($0.value)" }.sorted())
        #expect(counts.allSatisfy { $0 >= 40 })
        #expect(SignpostTechnique.allCases.allSatisfy { used[$0, default: 0] >= 40 })
    }
}

@Suite struct SignpostGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: SignpostOptions) throws {
        for seed in UInt64(0)..<5 {
            let state = try SignpostRules.newGame(options: options, seed: seed)
            let board = state.board, name = "\(board.rows) \(board.numbers.map { $0 ?? 0 })"
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == SignpostState(board: board), "a partida começa sem ligações")
            #expect(try SignpostRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let next) = SignpostSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(name)")
                continue
            }
            if options.size == .four { #expect(BruteForce.solutions(of: board, limit: 2) == [next], "\(name)") }
            #expect(SignpostRules.status(of: SignpostState(board: board, next: next)!) == .finished(.solved))
            for difficulty in SignpostDifficulty.allCases {
                let outcome = SignpostSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(next) : .stuck), "\(name)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try SignpostRules.newGame(options: SignpostOptions(size: .five, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["426*5", "44476", "30316", "00706", "16116"])
        #expect(board.numbers.map { $0 ?? 0 } == [0, 0, 0, 25] + Array(repeating: 0, count: 10) + [1, 11] + Array(repeating: 0, count: 9))
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try SignpostRules.newGame(options: SignpostOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try SignpostRules.newGame(options: SignpostOptions(size: .seven, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `SIGNPOST_SAMPLES=100 scripts/jogos rules Signpost generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["SIGNPOST_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var numbers = 0, used: [SignpostTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var board: SignpostBoard?
                let time = try ContinuousClock().measure {
                    board = try SignpostRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                numbers += board!.numbers.count { $0 != nil }
                for step in SignpostSolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = SignpostTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Setas \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms, números \(numbers / samples); \(techniques)")
        }
    }
}

@Suite struct SignpostRulesTests {
    /// 1 → 2 ↓ 3 ← 4 no papel 2 × 2: o 1 aponta para a direita, o 2 para baixo e o 3 para a esquerda.
    private let board = SignpostBoard(arrows: ["24", "*6"], numbers: [1, 0, 4, 0])!

    @Test func followsTheRulesContract() throws {
        let options = SignpostOptions(size: .four)
        let start = try SignpostRules.newGame(options: options, seed: 3)
        try checkRules(SignpostRules.self, options: options, seed: 3, choose: { state, random in
            while true {
                let cell = random.int(below: state.board.count)
                let move: SignpostMove = switch random.int(below: 8) {
                case 0: .cut(from: cell)
                case 1: .isolate(cell: cell)
                default: .link(from: cell, to: random.element(of: state.board.targets(of: cell)) ?? cell)
                }
                if SignpostRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(SignpostState(board: state.board, next: state.next) == state, "sem círculos nem casas repetidas")
        })
        #expect(SignpostBoard(arrows: start.board.rows, numbers: start.board.numbers.map { $0 ?? 0 }) == start.board)
    }

    @Test func linksCutsAndLabels() throws {
        var state = SignpostState(board: board)
        #expect(SignpostRules.applying(.link(from: 0, to: 2), to: state) == nil, "a seta não aponta para lá")
        #expect(SignpostRules.applying(.link(from: 2, to: 0), to: state) == nil, "a última não tem seta")
        #expect(SignpostRules.applying(.cut(from: 0), to: state) == nil)
        #expect(SignpostRules.applying(.link(from: 0, to: 9), to: state) == nil)
        state = try #require(SignpostRules.applying(.link(from: 1, to: 3), to: state))
        #expect(SignpostAnalysis(of: state).labels == [.number(1), .step(chain: 0, place: 1), .number(4), .step(chain: 0, place: 2)])
        #expect(SignpostRules.applying(.link(from: 1, to: 3), to: state) == nil, "já está ligada")
        state = try #require(SignpostRules.applying(.link(from: 0, to: 1), to: state))
        #expect(SignpostAnalysis(of: state).labels == [.number(1), .number(2), .number(4), .number(3)])
        #expect(SignpostRules.status(of: state) == .playing)
        state = try #require(SignpostRules.applying(.link(from: 3, to: 2), to: state))
        #expect(SignpostRules.status(of: state) == .finished(.solved))
        state = try #require(SignpostRules.applying(.isolate(cell: 1), to: state))
        #expect(state.next == [nil, nil, nil, 2])
    }

    @Test func refusesCirclesAndShowsConflicts() throws {
        // Três casas em linha: 1 → · ← ·, com o fim depois.
        let line = try #require(SignpostBoard(arrows: ["226*"], numbers: [1, 0, 0, 4]))
        var state = try #require(SignpostRules.applying(.link(from: 1, to: 2), to: SignpostState(board: line)))
        #expect(SignpostRules.applying(.link(from: 2, to: 1), to: state) == nil, "fecharia um círculo")
        state = try #require(SignpostRules.applying(.link(from: 0, to: 3), to: state))
        #expect(SignpostAnalysis(of: state).conflicts == [0, 3], "o 4 não vem depois do 1")
        // Ligar de novo tira a ligação que ocupava o lugar.
        state = try #require(SignpostRules.applying(.link(from: 1, to: 3), to: state))
        #expect(state.next == [nil, 3, nil, nil])
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(SignpostBoard(arrows: ["24", "*6"], numbers: [1, 0, 0, 0]) == nil, "falta o último")
        #expect(SignpostBoard(arrows: ["24", "*6"], numbers: [1, 4, 0, 0]) == nil, "a casa sem seta não é a última")
        #expect(SignpostBoard(arrows: ["24", "*6"], numbers: [1, 1, 4, 0]) == nil)
        #expect(SignpostBoard(arrows: ["28", "*6"], numbers: [1, 0, 4, 0]) == nil)
        let state = try #require(SignpostRules.applying(.link(from: 0, to: 1), to: SignpostState(board: board)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(SignpostState.self, from: data) == state)
        #expect(SignpostState(board: board, next: [1, 3, nil, nil]) != nil)
        #expect(SignpostState(board: board, next: [2, nil, nil, nil]) == nil)
        let text = String(decoding: data, as: UTF8.self)
        let broken = text.replacingOccurrences(of: "\"24\"", with: "\"44\"")
        #expect(broken != text)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(SignpostState.self, from: Data(broken.utf8)) }
    }
}

@Suite struct SignpostHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: SignpostOptions) throws {
        for seed in UInt64(7)..<10 {
            var state = try SignpostRules.newGame(options: options, seed: seed)
            var count = 0
            while let hint = SignpostRules.hint(for: state) {
                if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
                state = try #require(SignpostRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 100)
            }
            #expect(SignpostRules.status(of: state) == .finished(.solved))
        }
    }

    /// Ligações erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5)
        for seed in UInt64(0)..<30 {
            let options = SignpostOptions(size: .five, difficulty: SignpostDifficulty.allCases[Int(seed % 3)])
            var state = try SignpostRules.newGame(options: options, seed: seed)
            for cell in 0..<state.board.count where random.chance(1, in: 2) {
                guard let target = random.element(of: state.board.targets(of: cell)) else { continue }
                state = SignpostRules.applying(.link(from: cell, to: target), to: state) ?? state
            }
            var count = 0
            while let hint = SignpostRules.hint(for: state) {
                state = try #require(SignpostRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 100)
            }
            #expect(SignpostRules.status(of: state) == .finished(.solved))
        }
    }

    @Test func noHintWithoutAUniqueSolution() {
        // O 1 pode ir a qualquer das duas do meio, que apontam uma para a outra e para o fim.
        let board = SignpostBoard(arrows: ["222*"], numbers: [1, 0, 0, 4])!
        #expect(SignpostRules.hint(for: SignpostState(board: board)) != nil)
        let open = SignpostBoard(arrows: ["334", "024", "11*"], numbers: [1, 0, 0, 0, 0, 0, 0, 0, 9])!
        #expect(BruteForce.solutions(of: open).count != 1)
        #expect(SignpostRules.hint(for: SignpostState(board: open)) == nil)
    }
}
