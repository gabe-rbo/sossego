import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import FloodRules

/// Referência lenta e independente: pinta o texto casa por casa e tenta todas as sequências.
private enum Reference {
    static func fill(_ rows: [[Character]], _ color: Character) -> [[Character]] {
        var rows = rows
        let old = rows[0][0]
        func spread(_ row: Int, _ column: Int) {
            guard rows.indices.contains(row), rows[row].indices.contains(column), rows[row][column] == old else { return }
            rows[row][column] = "#"
            spread(row + 1, column)
            spread(row - 1, column)
            spread(row, column + 1)
            spread(row, column - 1)
        }
        spread(0, 0)
        return rows.map { $0.map { $0 == "#" ? color : $0 } }
    }

    /// O menor número de jogadas, por largura.
    static func fewest(_ start: [[Character]], colors: [Character]) -> Int {
        var layer: Set = [start], count = 0
        while !layer.contains(where: { Set($0.joined()).count == 1 }) {
            layer = Set(layer.flatMap { rows in colors.filter { $0 != rows[0][0] }.map { fill(rows, $0) } })
            count += 1
        }
        return count
    }
}

private func characters(_ state: FloodState) -> [[Character]] {
    (0..<state.size.rows).map { row in (0..<state.size.columns).map { Character("\(state.cells[row * state.size.columns + $0])") } }
}

private func follow(_ path: [Int], from state: FloodState) -> FloodState? {
    path.reduce(state) { state, color in state.flatMap { FloodRules.applying(.fill(color), to: $0) } }
}

private func grid(_ rows: [String], colors: Int, limit: Int) -> FloodState? {
    FloodState(size: GridSize(rows: rows.count, columns: rows[0].count), cells: rows.flatMap { $0.map { $0.wholeNumberValue! } }, colors: colors, limit: limit)
}

private func name(_ color: Int) -> String { "a cor \(color)" }

@Suite struct FloodSolverTests {
    @Test func matchesTheReference() throws {
        var random = SeededGenerator(seed: 9), tight = 0, count = 0
        for _ in 0..<150 {
            let size = GridSize(rows: 3 + random.int(below: 2), columns: 3 + random.int(below: 3)), colors = 3 + random.int(below: 2)
            guard let state = FloodState(size: size, cells: (0..<size.count).map { _ in random.int(below: colors) }, colors: colors, limit: 40) else { continue }
            let truth = Reference.fewest(characters(state), colors: (0..<colors).map { Character("\($0)") })
            let solver = FloodSolver(state), path = try #require(solver.solve())
            #expect(path.count == truth, "\(characters(state))")
            #expect(follow(path, from: state)?.isUniform == true)
            #expect(solver.atLeast <= truth)
            #expect(solver.solve(within: truth - 1) == nil && solver.solve(within: truth)?.count == truth)
            count += 1
            if solver.atLeast == truth { tight += 1 }
        }
        print("Maré de cores: \(count) grades pequenas, o piso é exato em \(tight)")
        #expect(count > 140)
    }

    /// Uma cor longe da área nunca adianta: recusar essas jogadas não esconde nenhum caminho mais curto.
    @Test func fillingMatchesTheReference() throws {
        for seed in UInt64(0)..<30 {
            var state = try FloodRules.newGame(options: FloodOptions(side: FloodOptions.sides[Int(seed) % 3], colors: 4 + Int(seed) % 4), seed: seed)
            var random = SeededGenerator(seed: seed)
            while !FloodRules.status(of: state).isFinished {
                let before = characters(state)
                for color in 0..<state.colors where !state.reachable.contains(color) {
                    #expect(FloodRules.applying(.fill(color), to: state) == nil)
                }
                let color = random.element(of: state.reachable.sorted())!, area = state.area.count
                state = try #require(FloodRules.applying(.fill(color), to: state))
                #expect(characters(state) == Reference.fill(before, Character("\(color)")))
                #expect(state.area.count > area)
            }
        }
    }
}

@Suite struct FloodGeneratorTests {
    @Test(arguments: FloodOptions.sides, FloodOptions.colorCounts)
    func boardsKeepTheirPromise(side: Int, colors: Int) throws {
        var slowest = Duration.zero, limits: [Int] = []
        for seed in UInt64(0)..<6 {
            var previous = Int.max
            for level in FloodLevel.allCases {
                let options = FloodOptions(side: side, colors: colors, level: level)
                var state: FloodState?
                slowest = max(slowest, try ContinuousClock().measure { state = try FloodRules.newGame(options: options, seed: seed) })
                let game = try #require(state)
                #expect(try FloodRules.newGame(options: options, seed: seed) == game)
                #expect(Set(game.cells).count == colors && FloodRules.status(of: game) == .playing)
                let path = try #require(FloodSolver(game).solve())
                #expect(game.limit == path.count + level.slack(over: path.count) && game.limit < previous)
                #expect(follow(path, from: game)?.isUniform == true)
                previous = game.limit
                if level == .hard { limits.append(game.limit) }
            }
        }
        print("Maré de cores, \(side) × \(side), \(colors) cores: difícil em \(limits), mais lenta em \(slowest / .milliseconds(1)) ms")
    }

    /// O limite depende da busca: mudar a ordem dela muda a partida de uma semente.
    @Test func seedIsStableForever() throws {
        let state = try FloodRules.newGame(options: FloodOptions(side: 8, colors: 5, level: .hard), seed: 42)
        #expect(state.cells.map(String.init).joined() == "2424123313030410003323110403221233431002412104122132021041213240")
        #expect(state.limit == 11)
    }

    @Test func survivesBrokenOptionsAndCancelling() async throws {
        #expect(try FloodRules.newGame(options: FloodOptions(side: 0, colors: 99), seed: 1).size.rows == 12)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try FloodRules.newGame(options: FloodOptions(side: 16), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}

@Suite struct FloodRulesTests {
    @Test func followsTheRulesContract() throws {
        for side in FloodOptions.sides {
            try checkRules(FloodRules.self, options: FloodOptions(side: side), seed: 3, choose: { state, random in
                if !state.trail.isEmpty, random.chance(1, in: 8) { return .back(1 + random.int(below: state.trail.count)) }
                return random.element(of: state.reachable.sorted()).map { .fill($0) }
            }, invariant: { state in
                #expect(state.movesLeft >= 0)
                #expect(state.area.allSatisfy { state.cells[$0] == state.color })
            })
        }
    }

    @Test func movesVictoryAndDefeat() throws {
        let start = try #require(grid(["012", "012"], colors: 4, limit: 2))
        #expect(start.reachable == [1])
        for color in [-1, 0, 2, 3, 9] { #expect(FloodRules.applying(.fill(color), to: start) == nil) }
        let next = try #require(FloodRules.applying(.fill(1), to: start))
        #expect(next.cells == [1, 1, 2, 1, 1, 2] && next.movesLeft == 1 && FloodRules.status(of: next) == .playing)
        #expect(FloodRules.applying(.back(1), to: next) == start)
        #expect(FloodRules.applying(.back(2), to: next) == nil && FloodRules.applying(.back(0), to: next) == nil)
        // A última jogada ainda vale.
        #expect(FloodRules.status(of: try #require(FloodRules.applying(.fill(2), to: next))) == .finished(.solved))

        let short = try #require(grid(["012", "012"], colors: 3, limit: 1)), end = try #require(FloodRules.applying(.fill(1), to: short))
        #expect(FloodRules.status(of: end) == .finished(.lost) && FloodRules.applying(.fill(2), to: end) == nil)
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(grid(["00", "00"], colors: 3, limit: 5) == nil && grid(["01", "03"], colors: 3, limit: 5) == nil)
        #expect(grid(["01", "02"], colors: 3, limit: 0) == nil && grid(["01", "02"], colors: 8, limit: 5) == nil && grid(["01"], colors: 3, limit: 5) == nil)
        let state = try #require(FloodRules.applying(.fill(1), to: grid(["012", "012"], colors: 4, limit: 3)!))
        let data = try JSONEncoder().encode(state), text = String(decoding: data, as: UTF8.self)
        #expect(try JSONDecoder().decode(FloodState.self, from: data) == state)
        for (old, new) in [("\"trail\":[1]", "\"trail\":[2]"), ("\"trail\":[1]", "\"trail\":[1,2,1]"), ("\"012\",\"012\"", "\"012\",\"01\""), ("\"012\",\"012\"", ""), ("\"012\",\"012\"", "\"01x\",\"012\"")] {
            let broken = text.replacingOccurrences(of: old, with: new)
            #expect(broken != text)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(FloodState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct FloodHintTests {
    /// Do começo, as dicas sempre terminam dentro do limite, mesmo no Difícil, e nunca pedem para voltar.
    @Test(arguments: FloodOptions.sides, FloodOptions.colorCounts)
    func hintsAlwaysReachTheEnd(side: Int, colors: Int) throws {
        for seed in UInt64(0)..<5 {
            var state = try FloodRules.newGame(options: FloodOptions(side: side, colors: colors, level: .hard), seed: seed)
            while let hint = FloodRules.hint(for: state, name: name) {
                #expect(hint.reason == .way)
                state = try #require(FloodRules.applying(hint.move, to: state))
            }
            #expect(FloodRules.status(of: state) == .finished(.solved), "\(side) \(colors) \(seed)")
        }
    }

    /// Depois de jogadas ao acaso, a dica acha um caminho ou volta até onde há um. Dali em diante, elas terminam.
    @Test func hintsRecover() throws {
        var random = SeededGenerator(seed: 4), reasons: [String: Int] = [:], slowest = Duration.zero, phrases: Set<String> = []
        for round in 0..<45 {
            let options = FloodOptions(side: FloodOptions.sides[round % 3], colors: 4 + round % 4, level: FloodLevel.allCases[round / 3 % 3])
            var state = try FloodRules.newGame(options: options, seed: UInt64(round))
            for _ in 0..<(1 + random.int(below: state.limit - 1)) {
                let color = random.element(of: state.reachable.sorted())!, next = FloodRules.applying(.fill(color), to: state)!
                if FloodRules.status(of: next).isFinished { break }
                state = next
            }
            var backs = 0
            while !FloodRules.status(of: state).isFinished {
                var hint: FloodHint?
                slowest = max(slowest, ContinuousClock().measure { hint = FloodRules.hint(for: state, name: name) })
                let found = try #require(hint, "\(round)")
                phrases.insert(found.explanation.replacing(/[0-9]+/, with: "N"))
                reasons["\(found.reason)", default: 0] += 1
                if found.reason != .way { backs += 1 }
                state = try #require(FloodRules.applying(found.move, to: state))
            }
            #expect(FloodRules.status(of: state) == .finished(.solved) && backs <= 1, "\(round)")
        }
        print("Maré de cores, dicas no meio da partida:", reasons, "mais lenta: \(slowest / .milliseconds(1)) ms")
        for phrase in phrases.sorted() { print("•", phrase) }
    }
}
