import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import PegsRules

/// Referência lenta e independente: joga sobre o texto, linha por linha, e lembra tudo o que já viu.
private struct Reference {
    static func moves(_ rows: [[Character]]) -> [[[Character]]] {
        var result: [[[Character]]] = []
        for row in rows.indices {
            for column in rows[row].indices where rows[row][column] == "o" {
                for (down, right) in [(0, 1), (1, 0), (0, -1), (-1, 0)] {
                    let (r, c) = (row + 2 * down, column + 2 * right)
                    guard rows.indices.contains(r), rows[r].indices.contains(c), rows[r][c] == ".", rows[row + down][column + right] == "o" else { continue }
                    var next = rows
                    next[row][column] = "."
                    next[row + down][column + right] = "."
                    next[r][c] = "o"
                    result.append(next)
                }
            }
        }
        return result
    }

    static func canFinish(_ rows: [[Character]], _ seen: inout [[[Character]]: Bool]) -> Bool {
        if rows.joined().count(where: { $0 == "o" }) == 1 { return true }
        if let known = seen[rows] { return known }
        var answer = false
        for next in moves(rows) where canFinish(next, &seen) {
            answer = true
            break
        }
        seen[rows] = answer
        return answer
    }
}

private func characters(_ state: PegsState) -> [[Character]] { state.board.rows(state.pegs).map(Array.init) }

private func follow(_ jumps: [PegsJump], from state: PegsState) -> PegsState? {
    jumps.reduce(state) { state, jump in state.flatMap { PegsRules.applying(.jump(from: jump.from, to: jump.to), to: $0) } }
}

@Suite struct PegsSolverTests {
    @Test func matchesTheReference() throws {
        var random = SeededGenerator(seed: 6), solved = 0, impossible = 0, byParity = 0
        for _ in 0..<700 {
            let (rows, columns) = (3 + random.int(below: 2), 4 + random.int(below: 2))
            let text = (0..<rows).map { _ in String((0..<columns).map { _ in random.element(of: ["o", "o", ".", "o", ".", " "] as [Character])! }) }
            guard let state = PegsState(rows: text) else { continue }
            var seen: [[[Character]]: Bool] = [:]
            let truth = Reference.canFinish(characters(state), &seen), solver = PegsSolver(state.board)
            if !solver.parityAllowsOne(state.pegs) {
                byParity += 1
                #expect(!truth, "\(text)")
            }
            #expect(state.legalJumps.count == Reference.moves(characters(state)).count, "\(text)")
            switch solver.solve(state.pegs) {
            case .solved(let path):
                solved += 1
                #expect(truth && follow(path, from: state)?.count == 1, "\(text)")
            case .impossible:
                impossible += 1
                #expect(!truth, "\(text)")
            case .unknown: Issue.record("\(text)")
            }
        }
        print("Resta um: com saída \(solved), sem saída \(impossible), pela paridade \(byParity)")
        #expect(solved >= 60 && impossible >= 200 && byParity >= 60)
    }

    /// Todo começo oferecido tem solução, provada salto a salto.
    @Test func everyOpeningCanBeSolved() throws {
        for shape in PegsShape.allCases where !shape.isDrawn {
            let board = PegsGenerator.board(shape), solver = PegsSolver(board), openings = PegsGenerator.openings(shape)
            // Um de cada grupo de furos iguais por giro ou espelho.
            var tried: [GridPoint] = []
            for opening in openings where !tried.contains(where: { PegsGenerator.same($0, opening, board.size) }) {
                tried.append(opening)
                let state = try #require(PegsState(board: board, start: board.full & ~(1 << board.hole(at: opening)!)))
                let clock = ContinuousClock.now
                guard case .solved(let path) = solver.solve(state.pegs) else {
                    Issue.record("\(shape) \(opening)")
                    continue
                }
                print("Resta um, \(shape.title) \(opening.row),\(opening.column): \((ContinuousClock.now - clock) / .milliseconds(1)) ms")
                #expect(follow(path, from: state)?.count == 1 && path.count == board.holes.count - 2)
            }
            #expect(openings.count == Set(openings).count)
        }
        let octagon = PegsGenerator.board(.octagon)
        #expect(!PegsSolver(octagon).parityAllowsOne(octagon.full & ~(1 << octagon.hole(at: GridPoint(3, 3))!)))
    }
}

@Suite struct PegsGeneratorTests {
    @Test(arguments: PegsShape.allCases)
    func boardsKeepTheirPromise(shape: PegsShape) throws {
        var starts: Set<[String]> = []
        for seed in UInt64(0)..<20 {
            let options = PegsOptions(shape: shape, opening: .drawn)
            let state = try PegsRules.newGame(options: options, seed: seed)
            #expect(try PegsRules.newGame(options: options, seed: seed) == state)
            #expect(PegsRules.status(of: state) == .playing && state.trail.isEmpty)
            starts.insert(state.board.rows(state.start))
            if shape.isDrawn {
                guard case .solved(let path) = PegsSolver(state.board).solve(state.pegs) else {
                    Issue.record("\(shape) \(seed)")
                    continue
                }
                #expect(follow(path, from: state)?.count == 1)
            } else {
                #expect(state.count == state.board.holes.count - 1)
            }
            if shape == .large, seed < 2 { print(state.board.rows(state.start).joined(separator: "\n") + "\n") }
        }
        #expect(starts.count >= (shape.isDrawn ? 20 : 5))
    }

    @Test func seedIsStableForever() throws {
        let state = try PegsRules.newGame(options: PegsOptions(shape: .small), seed: 42)
        #expect(state.board.rows(state.start) == [".oo. ", ".ooo.", "oo..o", "o.ooo", " o.oo"])
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try PegsRules.newGame(options: PegsOptions(shape: .large), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}

@Suite struct PegsRulesTests {
    @Test func followsTheRulesContract() throws {
        for shape in PegsShape.allCases {
            try checkRules(PegsRules.self, options: PegsOptions(shape: shape), seed: 3, choose: { state, random in
                if !state.trail.isEmpty, random.chance(1, in: 8) { return .back(1 + random.int(below: state.trail.count)) }
                return random.element(of: state.legalJumps).map { .jump(from: $0.from, to: $0.to) }
            }, invariant: { state in
                #expect(state.count == state.start.nonzeroBitCount - state.trail.count, "cada salto tira um pino")
                #expect(state.pegs & ~state.board.full == 0)
            })
        }
    }

    @Test func movesVictoryAndDefeat() throws {
        let start = try #require(PegsState(rows: ["oo.o"]))
        #expect(PegsRules.applying(.jump(from: 3, to: 1), to: start) == nil, "o furo do meio está vazio")
        #expect(PegsRules.applying(.jump(from: 1, to: 3), to: start) == nil)
        #expect(PegsRules.applying(.back(1), to: start) == nil && PegsRules.applying(.back(0), to: start) == nil)
        let next = try #require(PegsRules.applying(.jump(from: 0, to: 2), to: start))
        #expect(next.board.rows(next.pegs) == ["..oo"] && PegsRules.status(of: next) == .playing)
        #expect(PegsRules.applying(.back(1), to: next) == start && PegsRules.applying(.back(2), to: next) == nil)
        let end = try #require(PegsRules.applying(.jump(from: 3, to: 1), to: next))
        #expect(PegsRules.status(of: end) == .finished(.solved))
        #expect(PegsRules.status(of: try #require(PegsState(rows: ["o..o"]))) == .finished(.lost))
        // Não se salta por cima de um lugar sem furo.
        #expect(PegsRules.status(of: try #require(PegsState(rows: ["o o.", "o..."]))) == .finished(.lost))
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(PegsState(rows: ["oo", "o"]) == nil && PegsState(rows: ["ox."]) == nil && PegsState(rows: ["ooo"]) == nil && PegsState(rows: ["o.."]) == nil)
        let state = try #require(PegsRules.applying(.jump(from: 0, to: 2), to: PegsState(rows: ["oo.o"])!))
        let data = try JSONEncoder().encode(state), text = String(decoding: data, as: UTF8.self)
        #expect(try JSONDecoder().decode(PegsState.self, from: data) == state)
        for new in ["[[0,3]]", "[[0]]", "[[0,2],[0,2]]"] {
            let broken = text.replacingOccurrences(of: "[[0,2]]", with: new)
            #expect(broken != text)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(PegsState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct PegsHintTests {
    /// Do começo de qualquer tabuleiro, as dicas levam até o fim sem nunca pedir para voltar.
    @Test(arguments: PegsShape.allCases)
    func hintsAlwaysReachTheEnd(shape: PegsShape) throws {
        var state = try PegsRules.newGame(options: PegsOptions(shape: shape), seed: 7), slowest = Duration.zero
        while let hint = PegsRules.hint(for: state) {
            #expect(hint.reason == .way)
            slowest = max(slowest, ContinuousClock().measure { _ = PegsRules.hint(for: state) })
            state = try #require(PegsRules.applying(hint.move, to: state))
        }
        #expect(PegsRules.status(of: state) == .finished(.solved))
        print("Resta um, \(shape.title): dica mais lenta em \(slowest / .milliseconds(1)) ms")
    }

    /// Depois de saltos ao acaso, a dica acha saída ou volta até onde há uma.
    @Test func hintsRecoverFromDeadEnds() throws {
        var random = SeededGenerator(seed: 2), reasons: [String: Int] = [:], slowest = Duration.zero, phrases: Set<String> = []
        for round in 0..<40 {
            let shape = PegsShape.allCases[round % PegsShape.allCases.count]
            var state = try PegsRules.newGame(options: PegsOptions(shape: shape), seed: UInt64(round))
            for _ in 0..<(6 + random.int(below: state.count - 8)) {
                guard let jump = random.element(of: state.legalJumps), let next = PegsRules.applying(.jump(from: jump.from, to: jump.to), to: state),
                      !PegsRules.status(of: next).isFinished else { break }
                state = next
            }
            var hint: PegsHint?
            slowest = max(slowest, ContinuousClock().measure { hint = PegsRules.hint(for: state) })
            let first = try #require(hint, "\(shape) \(round)")
            reasons["\(first.reason)", default: 0] += 1
            phrases.insert(first.explanation.replacing(/[0-9]+/, with: "N"))
            state = try #require(PegsRules.applying(first.move, to: state))
            // Ao voltar até o começo, a busca cuidadosa acha a saída.
            guard let second = PegsRules.hint(for: state) else {
                #expect(PegsRules.status(of: state) == .finished(.solved))
                continue
            }
            #expect(second.reason == .way, "\(shape) \(round)")
        }
        print("Resta um, dicas no meio da partida:", reasons, "mais lenta: \(slowest / .milliseconds(1)) ms")
        for phrase in phrases.sorted() { print("•", phrase) }
    }
}
