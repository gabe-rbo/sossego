import CardCore
@testable import FreeCellRules
import SuiteCore
import SuiteTestSupport
import Testing

@Suite struct FreeCellTests {
    @Test(arguments: 1...4) func followsTheContract(freeCells: Int) throws {
        for seed in 0..<6 as Range<UInt64> {
            try checkRules(
                FreeCellRules.self, options: Options(freeCells: freeCells), seed: seed, maxMoves: 150,
                choose: { state, random in random.element(of: FreeCellRules.legalMoves(in: state)) },
                invariant: checkPosition)
        }
    }

    @Test(arguments: 1...4) func everyDealHasAProof(freeCells: Int) throws {
        for seed in 100..<112 as Range<UInt64> {
            let state = try FreeCellRules.newGame(options: Options(freeCells: freeCells), seed: seed)
            #expect(state.columns.map(\.count) == [7, 7, 7, 7, 6, 6, 6, 6])
            #expect(state.cells == Array(repeating: nil, count: freeCells))
            let solution = try #require(FreeCellRules.solution(of: state, maxStates: FreeCellRules.dealBudget))
            let end = try #require(replay(solution, on: state))
            #expect(FreeCellRules.status(of: end) == .finished(.solved))
        }
    }

    /// Mudar o sorteio, o limite de busca ou a ordem dos movimentos muda as partidas de todos.
    @Test func seedIsStableForever() throws {
        let hard = try FreeCellRules.newGame(options: Options(freeCells: 1), seed: 7)
        let names = hard.columns.map { $0.map(\.description).joined(separator: " ") }
        #expect(names == [
            "5♦ 4♣ J♠ 8♣ 4♠ K♥ 5♥", "K♣ 6♣ 8♥ 3♥ 7♠ Q♦ 10♠", "2♥ 7♦ K♠ 8♦ Q♠ 8♠ A♦", "3♣ Q♥ Q♣ 6♦ 9♣ 2♠ 5♠",
            "4♦ 4♥ 10♣ 3♦ 9♥ J♥", "A♥ 9♠ 2♣ J♣ 6♠ J♦", "10♦ 7♥ A♣ 10♥ 2♦ 5♣", "3♠ 9♦ 7♣ K♦ 6♥ A♠",
        ])
    }

    @Test func legalMovesMatchApplying() throws {
        for freeCells in [1, 4] {
            var random = SeededGenerator(seed: UInt64(freeCells))
            var state = try FreeCellRules.newGame(options: Options(freeCells: freeCells), seed: 3)
            for step in 0..<150 {
                let listed = FreeCellRules.legalMoves(in: state)
                if step.isMultiple(of: 15) {
                    let accepted = moveSpace.filter { FreeCellRules.applying($0, to: state) != nil }
                    #expect(Set(accepted) == Set(listed))
                    #expect(listed.count == Set(listed).count)
                }
                guard let next = random.element(of: listed) else { break }
                state = try #require(FreeCellRules.applying(next, to: state))
            }
        }
    }

    /// Sequência de dama a dez, com o rei de copas esperando numa coluna.
    private func runPosition(cells: [Card], emptyColumns: Int) -> State {
        var columns: [[Card]] = [
            [card(.queen, .spades), card(.jack, .hearts), card(.ten, .clubs)],
            [card(.king, .hearts)],
        ]
        // O resto dos quatro naipes enche as outras colunas, sem deixar fundação além do nove.
        let shown = Set(columns.flatMap { $0 } + cells)
        var rest = Suit.allCases.flatMap { suit in from(.ten, suit) }.filter { !shown.contains($0) }
        for index in 0..<(6 - emptyColumns) {
            let take = index == 5 - emptyColumns ? rest.count : 1
            columns.append(Array(rest.prefix(take)))
            rest.removeFirst(min(take, rest.count))
        }
        return position(Options(freeCells: 2), cells: cells, columns: columns)
    }

    @Test func longRunsNeedRoom() {
        let onKing = Move(from: .column(0), to: .column(1), count: 3)
        #expect(FreeCellRules.applying(onKing, to: runPosition(cells: [], emptyColumns: 0)) != nil)
        let busy = runPosition(cells: [card(.king, .spades)], emptyColumns: 0)
        #expect(FreeCellRules.applying(onKing, to: busy) == nil)
        #expect(FreeCellRules.capacity(to: .column(1), in: busy) == 2)
        let helped = runPosition(cells: [card(.king, .spades)], emptyColumns: 1)
        #expect(FreeCellRules.applying(onKing, to: helped) != nil)
        // A coluna vazia de destino não conta como apoio.
        #expect(FreeCellRules.capacity(to: .column(7), in: helped) == 2)
        #expect(FreeCellRules.applying(Move(from: .column(0), to: .column(7), count: 3), to: helped) == nil)
        #expect(FreeCellRules.applying(Move(from: .column(0), to: .column(7), count: 2), to: helped) != nil)
    }

    @Test func refusesWhatTheRulesForbid() {
        let state = position(
            cells: [card(.queen, .diamonds)],
            columns: [[card(.king, .clubs)], [card(.queen, .clubs)], [card(.king, .diamonds)]])
        func isLegal(_ move: Move) -> Bool { FreeCellRules.applying(move, to: state) != nil }
        #expect(isLegal(Move(from: .cell(0), to: .column(0))))
        #expect(!isLegal(Move(from: .cell(0), to: .column(2))), "mesma cor")
        #expect(!isLegal(Move(from: .cell(0), to: .cell(1))))
        #expect(!isLegal(Move(from: .column(1), to: .column(0))), "mesma cor")
        #expect(!isLegal(Move(from: .foundation(.clubs), to: .column(3))), "a fundação não devolve")
        #expect(isLegal(Move(from: .column(1), to: .foundation(.clubs))))
        #expect(!isLegal(Move(from: .column(1), to: .foundation(.spades))))
    }

    @Test func collectsOnlyWhatIsSafe() throws {
        // Ouros e copas parados no ás: o três de paus ainda pode precisar de receber um dois vermelho.
        let state = position(columns: [
            from(.three, .clubs), from(.two, .diamonds), from(.two, .hearts), from(.king, .spades),
        ])
        let move = try #require(FreeCellRules.safeAutoMove(in: state))
        #expect(move.to == .foundation(.diamonds) || move.to == .foundation(.hearts))
    }

    @Test func finishesWhenEveryColumnIsInOrder() throws {
        let sorted = position(columns: [from(.nine, .clubs), from(.nine, .diamonds), from(.ten, .hearts)])
        let moves = FreeCellRules.finishingMoves(in: sorted)
        #expect(moves.count == 14)
        let end = try #require(replay(moves, on: sorted))
        #expect(FreeCellRules.status(of: end) == .finished(.solved))

        let blocked = position(columns: [[card(.queen, .clubs), card(.king, .clubs)]])
        #expect(FreeCellRules.finishingMoves(in: blocked).isEmpty)
    }

    @Test func oneClickPrefersTheBestPlace() {
        let state = position(columns: [
            [card(.king, .hearts), card(.queen, .spades)],
            [card(.king, .diamonds)],
            [card(.king, .spades), card(.jack, .hearts)],
            [card(.king, .clubs), card(.queen, .clubs), card(.queen, .diamonds), card(.queen, .hearts),
             card(.jack, .clubs), card(.jack, .diamonds), card(.jack, .spades)],
        ])
        // A fundação vem primeiro; depois uma coluna onde encaixar, antes de coluna vazia ou célula.
        #expect(FreeCellRules.bestMove(forRunAt: card(.jack, .hearts), in: state)?.to == .foundation(.hearts))
        #expect(FreeCellRules.bestMove(forRunAt: card(.queen, .spades), in: state)?.to == .column(1))
        // Um rei sozinho não passeia entre colunas vazias: vai para a célula.
        #expect(FreeCellRules.bestMove(forRunAt: card(.king, .diamonds), in: state)?.to == .cell(0))
        #expect(FreeCellRules.bestMove(forRunAt: card(.queen, .clubs), in: state) == nil, "coberta")
    }

    @Test func rejectsImpossibleStates() {
        #expect(State(columns: []) == nil)
        #expect(State(columns: Array(repeating: [], count: 8)) == nil, "faltam cartas")
        #expect(State(options: Options(freeCells: 9), columns: Array(repeating: [], count: 8)) == nil)
        #expect(throws: (any Error).self) {
            try FreeCellRules.newGame(options: Options(freeCells: 0), seed: 1)
        }
    }

    /// Cada semente aqui fazia a dica andar em círculo quando ela procurava de novo a cada jogada.
    @Test(arguments: [(1, 163), (2, 15), (3, 7), (4, 7), (2, 11)] as [(Int, UInt64)])
    func followingHintsFinishesTheGame(freeCells: Int, seed: UInt64) throws {
        var state = try FreeCellRules.newGame(options: Options(freeCells: freeCells), seed: seed)
        let hints = FreeCellRules.Hints()
        for _ in 0..<300 where !FreeCellRules.status(of: state).isFinished {
            let hint = try #require(hints.hint(for: state))
            #expect(!hint.explanation.isEmpty && !hint.cards.isEmpty)
            state = try #require(FreeCellRules.applying(hint.move, to: state))
        }
        #expect(FreeCellRules.status(of: state) == .finished(.solved))
    }

}

/// Juiz independente: percorre todas as jogadas das regras, sem nenhuma esperteza do solucionador.
private func canBeSolved(_ start: State, limit: Int) -> Bool? {
    var seen: Set<String> = []
    var stack = [start]
    while let state = stack.popLast() {
        if FreeCellRules.status(of: state).isFinished { return true }
        for move in FreeCellRules.legalMoves(in: state) {
            let next = FreeCellRules.applying(move, to: state)!
            let key = next.columns.map { $0.map { String($0.id) }.joined(separator: ",") }.sorted().joined(separator: "|")
                + "/" + next.cells.map { $0?.id ?? -1 }.sorted().description
            if seen.insert(key).inserted {
                guard seen.count < limit else { return nil }
                stack.append(next)
            }
        }
    }
    return false
}

@Suite struct FreeCellSolverTests {
    /// Com uma célula só, muitas distribuições não têm solução e se esgotam em poucas posições. Onde a força
    /// bruta chega ao fim, o solucionador acha solução exatamente quando ela acha.
    @Test func agreesWithBruteForce() throws {
        var solvable = 0, unsolvable = 0
        // Finais de vinte cartas, do nove ao rei, que têm solução.
        for seed in 0..<100 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            let loose = random.shuffled(Suit.allCases.flatMap { from(.nine, $0) })
            var columns = [[Card]](repeating: [], count: 8)
            for (index, card) in loose.enumerated() { columns[index % 8].append(card) }
            let state = position(Options(freeCells: 1), columns: columns)
            guard canBeSolved(state, limit: 20_000) == true else { continue }
            let found = try #require(FreeCellRules.solution(of: state, maxStates: 100_000), "final \(seed)")
            #expect(replay(found, on: state).map { FreeCellRules.status(of: $0).isFinished } == true)
            solvable += 1
        }
        for seed in 0..<130 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            let state = FreeCellRules.shuffledDeal(options: Options(freeCells: 1), random: &random)
            guard let expected = canBeSolved(state, limit: 1_500) else { continue }
            let found = FreeCellRules.solution(of: state, maxStates: 100_000)
            #expect((found != nil) == expected, "semente \(seed)")
            if let found {
                let end = replay(found, on: state)
                #expect(end.map { FreeCellRules.status(of: $0).isFinished } == true)
            }
            if expected { solvable += 1 } else { unsolvable += 1 }
        }
        print("força bruta: \(solvable) posições com solução, \(unsolvable) sem")
        #expect(solvable > 50 && unsolvable > 30)
    }
}
