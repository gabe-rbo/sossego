import LatinKit
import SuiteCore
import Testing

/// Referência lenta e independente: preenche casa por casa e confere cada pista só com a grade cheia.
private struct Reference {
    struct Sum { let cells: [Int], total: Int }
    let side: Int
    let givens: [Int]
    let sums: [Sum]

    func solutions() -> [[Int]] {
        var values = Array(repeating: 0, count: side * side), found: [[Int]] = []
        func fill(_ cell: Int) {
            guard cell < values.count else {
                if sums.allSatisfy({ $0.cells.map { values[$0] }.reduce(0, +) == $0.total }) { found.append(values) }
                return
            }
            for digit in 1...side where givens[cell] == 0 || givens[cell] == digit {
                let row = cell / side, column = cell % side
                if (0..<column).contains(where: { values[row * side + $0] == digit })
                    || (0..<row).contains(where: { values[$0 * side + column] == digit }) { continue }
                values[cell] = digit
                fill(cell + 1)
            }
            values[cell] = 0
        }
        fill(0)
        return found
    }

    var puzzle: LatinPuzzle {
        LatinPuzzle(side: side, givens: givens, clues: sums.map { sum in
            LatinClue(cells: sum.cells) { sets in
                var support = sets.map { _ in DigitSet() }
                var chosen: [Int] = []
                func extend() {
                    if chosen.count == sets.count {
                        if chosen.reduce(0, +) == sum.total { for (i, d) in chosen.enumerated() { support[i].insert(DigitSet(d)) } }
                        return
                    }
                    for digit in sets[chosen.count].digits {
                        chosen.append(digit)
                        extend()
                        chosen.removeLast()
                    }
                }
                extend()
                return support[0].isEmpty ? nil : support
            }
        })
    }

    /// Quase sempre com solução, porque as somas saem de um quadrado pronto; às vezes uma delas é falsa.
    static func next(_ random: inout SeededGenerator) -> Reference {
        let side = 3 + random.int(below: 2)
        let square = randomLatinSquare(side: side, &random)
        var cells = random.shuffled(square.indices)
        var sums: [Sum] = []
        for _ in 0..<random.int(below: side * 2) where cells.count > 3 {
            let group = (0..<2 + random.int(below: 2)).map { _ in cells.removeLast() }
            let lie = random.chance(1, in: 40) ? 1 : 0
            sums.append(Sum(cells: group, total: group.map { square[$0] }.reduce(lie, +)))
        }
        let shown = random.int(below: 4)
        let givens = square.map { random.chance(shown, in: 12) ? $0 : 0 }
        return Reference(side: side, givens: givens, sums: sums)
    }
}

@Suite struct LatinSolverTests {
    @Test func solutionCountsMatchTheReference() {
        var random = SeededGenerator(seed: 1), counts = [0, 0, 0]
        for _ in 0..<1200 {
            let reference = Reference.next(&random)
            let truth = reference.solutions()
            counts[min(2, truth.count)] += 1
            let expected: LatinSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(LatinSolver.solutions(of: reference.puzzle) == expected)
            #expect(LatinSolver.uniqueSolution(of: reference.puzzle) == (truth.count == 1 ? truth[0] : nil))
        }
        print("LatinKit, 0/1/2+ soluções:", counts)
        #expect(counts.allSatisfy { $0 >= 30 })
    }

    /// Cada conclusão vale em todas as soluções, mesmo quando há várias.
    @Test func everyStepHoldsInEverySolution() {
        var random = SeededGenerator(seed: 2), used: [LatinTechnique: Int] = [:]
        for _ in 0..<1200 {
            let reference = Reference.next(&random)
            let truth = reference.solutions()
            let (steps, outcome) = LatinSolver.deduce(reference.puzzle, upTo: .hard)
            // Num enunciado impossível qualquer conclusão é verdadeira por falta de exemplo.
            for step in steps where !truth.isEmpty {
                used[step.technique, default: 0] += 1
                for change in step.changes {
                    #expect(truth.allSatisfy { change.digits.contains(DigitSet($0[change.cell])) }, "\(step)")
                }
            }
            switch outcome {
            case .solved(let values): #expect(truth == [values])
            case .contradiction: #expect(truth.isEmpty)
            case .stuck: break
            }
        }
        print("LatinKit, técnicas:", used)
        #expect(LatinTechnique.allCases.allSatisfy { used[$0, default: 0] >= 20 })
    }

    @Test func fastAndSlowReasoningAgree() {
        var random = SeededGenerator(seed: 3), levels: [LatinDifficulty?: Int] = [:]
        for _ in 0..<800 {
            let puzzle = Reference.next(&random).puzzle
            let slow = LatinDifficulty.allCases.first {
                if case .solved = LatinSolver.deduce(puzzle, upTo: $0).outcome { true } else { false }
            }
            #expect(LatinSolver.difficulty(of: puzzle) == slow)
            levels[slow, default: 0] += 1
        }
        print("LatinKit, níveis:", levels)
        #expect(LatinDifficulty.allCases.allSatisfy { levels[$0, default: 0] >= 8 })
    }

    @Test func smallBudgetNeverClaimsAProof() {
        let blank = LatinPuzzle(side: 5, clues: [])
        #expect(LatinSolver.solutions(of: blank, nodeBudget: 1) == .unproven)
        #expect(LatinSolver.solutions(of: blank) == .multiple)
    }
}

@Suite struct LatinSquareTests {
    @Test func squaresAreLatinAndVaried() {
        var random = SeededGenerator(seed: 4)
        for side in 1...9 {
            for _ in 0..<40 {
                let square = randomLatinSquare(side: side, &random)
                for line in LatinPuzzle.lines(side: side) {
                    #expect(Set(line.map { square[$0] }) == Set(1...side))
                }
            }
        }
        // Há 576 quadrados de lado 4: todos devem aparecer, sem que um domine.
        var seen: [[Int]: Int] = [:]
        for _ in 0..<12_000 { seen[randomLatinSquare(side: 4, &random), default: 0] += 1 }
        #expect(seen.count == 576)
        #expect(seen.values.max()! < 80)
    }
}

@Suite struct LatinEntriesTests {
    private let givens = [1, 0, 0, 0, 0, 0, 0, 0, 0]

    @Test func movesFollowTheContract() throws {
        let start = LatinEntries(side: 3, givens: givens)
        #expect(start.applying(.place(cell: 0, digit: 2), givens: givens) == nil, "casa impressa")
        #expect(start.applying(.place(cell: 9, digit: 2), givens: givens) == nil)
        #expect(start.applying(.place(cell: 1, digit: 4), givens: givens) == nil)
        #expect(start.applying(.erase(cell: 1), givens: givens) == nil, "nada a apagar")
        let noted = try #require(start.applying(.fillNotes, givens: givens))
        #expect(noted.notes[1].digits == [2, 3])
        #expect(noted.notes[4].digits == [1, 2, 3])
        let placed = try #require(noted.applying(.place(cell: 1, digit: 2), givens: givens))
        #expect(placed.notes[1].isEmpty && placed.notes[2].digits == [3] && placed.notes[4].digits == [1, 3])
        #expect(placed.applying(.toggleNote(cell: 1, digit: 3), givens: givens) == nil, "casa já escrita")
        #expect(placed.conflicts.isEmpty && placed.remaining == [2, 2, 3])
        let clash = try #require(placed.applying(.place(cell: 2, digit: 2), givens: givens))
        #expect(clash.conflicts == [1, 2])
        #expect(clash.notes == { var n = placed.notes; n[2] = []; return n }(), "número repetido não mexe nas anotações")
        let set = try #require(start.applying(.setNotes([.init(cell: 1, digits: DigitSet(3))]), givens: givens))
        #expect(set.notes[1].digits == [3])
        #expect(start.applying(.setNotes([.init(cell: 1, digits: DigitSet(4))]), givens: givens) == nil)
        #expect(start.applying(.setNotes([]), givens: givens) == nil)
    }

    @Test func rejectsBrokenEntries() {
        #expect(LatinEntries(side: 3, givens: givens, values: givens) != nil)
        #expect(LatinEntries(side: 3, givens: givens, values: [2] + Array(givens.dropFirst())) == nil)
        #expect(LatinEntries(side: 3, givens: givens, values: [1, 4] + Array(givens.dropFirst(2))) == nil)
        #expect(LatinEntries(side: 3, givens: givens, values: [1]) == nil)
        #expect(LatinEntries(side: 3, givens: givens, values: givens, notes: Array(repeating: DigitSet(1), count: 9)) == nil)
    }
}
