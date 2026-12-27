import Foundation
import SudokuRules
import SuiteCore
import SuiteTestSupport
import Testing

@Suite struct SudokuRulesTests {
    private let grid4 = [1, 0, 0, 0,
                         0, 0, 1, 0,
                         0, 1, 0, 0,
                         0, 0, 0, 1]

    @Test func followsTheContract() throws {
        for seed in UInt64(0)..<12 {
            let options = SudokuOptions(size: seed % 2 == 0 ? .six : .nine, diagonals: seed % 3 == 0)
            try checkRules(SudokuRules.self, options: options, seed: seed, choose: { state, random in
                while true {
                    let cell = random.int(below: state.values.count), digit = 1 + random.int(below: state.side)
                    let move: SudokuMove = switch random.int(below: 8) {
                    case 0: .erase(cell: cell)
                    case 1, 2: .toggleNote(cell: cell, digit: digit)
                    case 3: .fillNotes
                    default: .place(cell: cell, digit: digit)
                    }
                    if SudokuRules.applying(move, to: state) != nil { return move }
                }
            }, invariant: { state in
                #expect((0..<state.values.count).allSatisfy { state.givens[$0] == 0 || state.values[$0] == state.givens[$0] })
            })
        }
    }

    @Test func givensAndOutOfRangeAreRejected() throws {
        let state = try #require(SudokuState(side: 4, givens: grid4))
        for move: SudokuMove in [
            .place(cell: 0, digit: 2), .erase(cell: 0), .toggleNote(cell: 0, digit: 2),
            .place(cell: 1, digit: 0), .place(cell: 1, digit: 5), .place(cell: -1, digit: 1),
            .place(cell: 16, digit: 1), .erase(cell: 1), .toggleNote(cell: 1, digit: 9),
        ] {
            #expect(SudokuRules.applying(move, to: state) == nil, "\(move)")
        }
    }

    @Test func placingClearsNotesAroundOnlyWhenItFits() throws {
        var state = try #require(SudokuState(side: 4, givens: grid4))
        state = try #require(SudokuRules.applying(.toggleNote(cell: 2, digit: 2), to: state))
        state = try #require(SudokuRules.applying(.toggleNote(cell: 2, digit: 3), to: state))
        state = try #require(SudokuRules.applying(.toggleNote(cell: 3, digit: 2), to: state))
        // O 1 repete o que já existe na linha: nada some das anotações.
        let conflicting = try #require(SudokuRules.applying(.place(cell: 1, digit: 1), to: state))
        #expect(conflicting.conflicts == [0, 1, 9])
        #expect(conflicting.notes[2] == state.notes[2])
        let placed = try #require(SudokuRules.applying(.place(cell: 1, digit: 2), to: state))
        #expect(placed.conflicts.isEmpty)
        #expect(placed.notes[2] == UInt16.digit(3))
        #expect(placed.notes[3] == 0)
        #expect(SudokuRules.applying(.place(cell: 1, digit: 2), to: placed) == nil)
        #expect(SudokuRules.applying(.toggleNote(cell: 1, digit: 3), to: placed) == nil, "casa preenchida")
    }

    @Test func winsOnlyWithAValidFullBoard() throws {
        for seed in UInt64(0)..<6 {
            let options = SudokuOptions(size: seed % 2 == 0 ? .six : .nine, diagonals: seed >= 2)
            let start = try SudokuRules.newGame(options: options, seed: seed)
            let solution = ExactCover(side: start.side, diagonals: start.hasDiagonals).solutions(of: start.givens, limit: 2)[0]
            var state = start
            for i in solution.indices where state.givens[i] == 0 {
                #expect(SudokuRules.status(of: state) == .playing)
                state = try #require(SudokuRules.applying(.place(cell: i, digit: solution[i]), to: state))
            }
            #expect(SudokuRules.status(of: state) == .finished(.solved))
            // Trocar um número qualquer por outro desfaz a vitória.
            let i = solution.indices.first { start.givens[$0] == 0 }!
            let wrong = try #require(SudokuRules.applying(.place(cell: i, digit: solution[i] % start.side + 1), to: state))
            #expect(SudokuRules.status(of: wrong) == .playing)
        }
    }

    @Test func diagonalsCountOnlyInSudokuX() throws {
        let values = [1, 0, 0, 0,
                      0, 0, 0, 0,
                      0, 0, 1, 0,
                      0, 0, 0, 0]
        #expect(try #require(SudokuState(side: 4, givens: values)).conflicts.isEmpty)
        #expect(try #require(SudokuState(side: 4, diagonals: true, givens: values)).conflicts == [0, 10])
    }

    @Test func refusesCorruptedSaves() throws {
        let state = try #require(SudokuState(side: 4, givens: grid4))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(SudokuState.self, from: data) == state)
        let json = String(decoding: data, as: UTF8.self)
        for broken in [
            json.replacingOccurrences(of: "\"side\":4", with: "\"side\":5"),
            json.replacingOccurrences(of: "\"values\":[1", with: "\"values\":[2"),
            json.replacingOccurrences(of: "\"notes\":[0", with: "\"notes\":[64"),
        ] {
            #expect(broken != json)
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(SudokuState.self, from: Data(broken.utf8))
            }
        }
    }
}

@Suite struct SudokuHintTests {
    @Test(arguments: SudokuSize.allCases, SudokuDifficulty.allCases)
    func hintsLeadToTheSolution(size: SudokuSize, difficulty: SudokuDifficulty) throws {
        for diagonals in [false, true] {
            let options = SudokuOptions(size: size, difficulty: difficulty, diagonals: diagonals)
            let start = try SudokuRules.newGame(options: options, seed: 7)
            let solution = ExactCover(side: start.side, diagonals: diagonals).solutions(of: start.givens, limit: 2)[0]

            var state = start
            var hardest = SudokuTechnique.hiddenSingleInBox
            while !SudokuRules.status(of: state).isFinished {
                let hint = try #require(SudokuRules.hint(for: state))
                guard case .deduction(let technique) = hint.reason else {
                    Issue.record("Do enunciado, toda dica é uma dedução: \(hint)")
                    return
                }
                hardest = max(hardest, technique)
                #expect(!hint.explanation.isEmpty && !hint.evidence.isEmpty)
                #expect(hint.move == .place(cell: hint.target, digit: solution[hint.target]), "\(hint.explanation)")
                state = try #require(SudokuRules.applying(hint.move, to: state))
            }
            #expect(state.values == solution)
            #expect(hardest.difficulty <= difficulty)
            #expect(SudokuRules.hint(for: state) == nil)
        }
    }

    @Test func pointsOutMistakesFirst() throws {
        let start = try SudokuRules.newGame(options: .init(difficulty: .medium), seed: 5)
        let solution = ExactCover(side: 9, diagonals: false).solutions(of: start.givens, limit: 2)[0]
        let open = solution.indices.filter { start.givens[$0] == 0 }
        var state = start
        for i in open.prefix(3) {
            state = try #require(SudokuRules.applying(.place(cell: i, digit: solution[i] % 9 + 1), to: state))
        }
        for _ in 0..<3 {
            let hint = try #require(SudokuRules.hint(for: state))
            #expect(hint.reason == .mistake)
            state = try #require(SudokuRules.applying(hint.move, to: state))
        }
        #expect(state == start)
    }
}
