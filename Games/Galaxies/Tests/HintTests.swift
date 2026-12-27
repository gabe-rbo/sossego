import GalaxiesRules
import SuiteCore
import Testing

@Suite struct GalaxiesHintTests {
    /// Segue as dicas até o fim e as devolve.
    private func follow(from start: GalaxiesState, solution: [Int]) throws -> [GalaxiesHint] {
        var state = start
        var hints: [GalaxiesHint] = []
        while !GalaxiesRules.status(of: state).isFinished {
            let hint = try #require(GalaxiesRules.hint(for: state))
            #expect(!hint.explanation.isEmpty)
            #expect((hint.reason == .mistake) == (hint.galaxy == nil))
            if let galaxy = hint.galaxy {
                #expect(hint.move.cells.allSatisfy { solution[state.board.size.index($0)] == galaxy })
            }
            state = try #require(GalaxiesRules.applying(hint.move, to: state))
            hints.append(hint)
            try #require(hints.count <= 2 * state.owners.count)
        }
        #expect(state.owners == solution)
        #expect(GalaxiesRules.hint(for: state) == nil)
        return hints
    }

    @Test(arguments: GalaxiesSize.allCases, GalaxiesDifficulty.allCases)
    func hintsLeadToTheSolution(size: GalaxiesSize, difficulty: GalaxiesDifficulty) throws {
        var random = SeededGenerator(seed: 7)
        for seed in UInt64(20)..<23 {
            let start = try GalaxiesRules.newGame(options: GalaxiesOptions(size: size, difficulty: difficulty), seed: seed)
            let solution = try #require(uniqueSolution(of: start.board))
            let hardest = try follow(from: start, solution: solution).compactMap { hint -> GalaxiesDifficulty? in
                guard case .deduction(let technique) = hint.reason else {
                    Issue.record("Do tabuleiro vazio, toda dica é uma dedução: \(hint)")
                    return nil
                }
                return technique.difficulty
            }.max()
            #expect(hardest == difficulty)

            // Casas ao acaso, certas e erradas.
            var messy = start
            for cell in start.board.size.points where random.chance(1, in: 3) {
                let galaxy = random.int(below: start.board.dots.count)
                messy = GalaxiesRules.applying(GalaxiesMove(galaxy, cells: [cell]), to: messy) ?? messy
            }
            let hints = try follow(from: messy, solution: solution)
            let mistakes = hints.prefix { $0.reason == .mistake }.count
            #expect(hints.dropFirst(mistakes).allSatisfy { if case .deduction = $0.reason { true } else { false } })
        }
    }
}
