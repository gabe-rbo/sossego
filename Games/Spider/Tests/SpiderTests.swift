import CardCore
import SpiderRules
import SuiteCore
import SuiteTestSupport
import Testing

private typealias State = SpiderRules.State
private typealias Move = SpiderRules.Move
private typealias Options = SpiderRules.Options
private typealias Column = SpiderRules.Column

private let allOptions = SpiderRules.SuitCount.allCases.flatMap { suits in
    [false, true].map { Options(suits: suits, dealOntoEmpty: $0) }
}

private struct Broken: Error { let text: String }

private func allCards(_ state: State) -> [Card] {
    state.stock + state.completed.flatMap { $0 } + state.columns.flatMap { $0.faceDown + $0.faceUp }
}

/// Conferência independente da validação interna das regras.
private func checkPosition(_ state: State) throws {
    let cards = allCards(state)
    guard cards.count == 104, Set(cards).count == 104 else { throw Broken(text: "cartas") }
    // Cada carta aparece o mesmo número de vezes: 8, 4 ou 2.
    let kinds = Dictionary(grouping: cards) { $0.suit!.rawValue * 13 + $0.rank!.rawValue }
    guard kinds.count == 13 * state.options.suits.rawValue,
          kinds.values.allSatisfy({ $0.count == 8 / state.options.suits.rawValue })
    else { throw Broken(text: "naipes") }
    for column in state.columns where column.faceUp.isEmpty && !column.faceDown.isEmpty {
        throw Broken(text: "carta sem virar")
    }
    for run in state.completed {
        guard run.map({ $0.rank!.rawValue }) == Array((1...13).reversed()), Set(run.map(\.suit)).count == 1
        else { throw Broken(text: "sequência retirada") }
    }
}

/// Todo o espaço de jogadas, incluindo as absurdas.
private let moveSpace: [Move] = [.deal] + (-1...10).flatMap { from in
    (-1...10).flatMap { to in (-1...20).map { Move.move(from: from, to: to, count: $0) } }
}

/// Prefere juntar o mesmo naipe e não desfazer o que juntou, para as partidas irem longe.
private func sensibleMove(_ state: State, _ random: inout SeededGenerator) -> Move? {
    let moves = SpiderRules.legalMoves(in: state)
    let joins = moves.filter { move in
        guard case let .move(from, to, count) = move else { return false }
        let cards = state.columns[from].faceUp
        let lead = cards[cards.count - count]
        let below = cards.count > count ? cards[cards.count - count - 1] : nil
        let isJoined = below.map { $0.suit == lead.suit && $0.rank!.rawValue == lead.rank!.rawValue + 1 } ?? false
        return !isJoined && state.columns[to].faceUp.last?.suit == lead.suit
    }
    if let join = random.element(of: joins) { return join }
    if random.chance(1, in: 12), moves.contains(.deal) { return .deal }
    return random.element(of: moves)
}

/// Cartas de um naipe, do valor `high` descendo até `low`.
private func run(_ high: Rank, _ low: Rank, _ suit: Suit = .spades, deck: Int = 0) -> [Card] {
    Rank.allCases.filter { $0 >= low && $0 <= high }.reversed().map { Card($0, suit, deck: deck) }
}

/// Uma posição parcial com um naipe: o que não for citado fica em sequências retiradas quando forma um
/// baralho inteiro, e no monte quando sobra.
private func position(_ options: Options = Options(), columns: [Column], stock: Int = 0) -> State {
    let used = Set(columns.flatMap { $0.faceDown + $0.faceUp })
    var completed: [[Card]] = []
    var rest: [Card] = []
    for deck in 0..<8 {
        let cards = run(.king, .ace, deck: deck)
        if used.isDisjoint(with: cards), stock == 0 || completed.count < 6 {
            completed.append(cards)
        } else {
            rest += cards.filter { !used.contains($0) }
        }
    }
    // O que sobra além do monte pedido vai para baixo, fechado, na última coluna.
    var tableau = columns + Array(repeating: Column(), count: SpiderRules.columnCount - columns.count)
    let held = Array(rest.prefix(stock))
    let buried = Array(rest.dropFirst(stock))
    if !buried.isEmpty {
        tableau[9] = Column(faceDown: Array(buried.dropLast()), faceUp: [buried.last!])
    }
    return State(options: options, columns: tableau, stock: held, completed: completed)!
}

@Suite struct SpiderTests {
    @Test(arguments: allOptions) func followsTheContract(options: SpiderRules.Options) throws {
        var completed = 0
        for seed in 0..<15 as Range<UInt64> {
            let match = try checkRules(
                SpiderRules.self, options: options, seed: seed, maxMoves: 250,
                choose: { state, random in sensibleMove(state, &random) }, invariant: checkPosition)
            completed += match.state.completed.count
        }
        // Com um naipe, até jogando a esmo saem sequências, e desfazer e salvar passam por elas.
        if options.suits == .one { #expect(completed > 0) }
    }

    @Test func dealsTheUsualLayout() throws {
        for options in allOptions {
            let state = try SpiderRules.newGame(options: options, seed: 3)
            #expect(state.columns.map(\.faceDown.count) == [5, 5, 5, 5, 4, 4, 4, 4, 4, 4])
            #expect(state.columns.allSatisfy { $0.faceUp.count == 1 })
            #expect(state.stock.count == 50 && state.completed.isEmpty)
            try checkPosition(state)
        }
    }

    /// Mudar o sorteio muda as partidas de todos.
    @Test func seedIsStableForever() throws {
        let state = try SpiderRules.newGame(options: Options(suits: .four), seed: 7)
        #expect(state.columns.map { $0.faceUp[0].description }.joined(separator: " ") == "8♦'1 6♣ 8♠'1 A♦ 8♣'1 10♥ K♣'1 Q♣'1 A♠ Q♥")
    }

    @Test func legalMovesMatchApplying() throws {
        for suits in SpiderRules.SuitCount.allCases {
            var random = SeededGenerator(seed: UInt64(suits.rawValue))
            var state = try SpiderRules.newGame(options: Options(suits: suits), seed: 5)
            for step in 0..<200 {
                let listed = SpiderRules.legalMoves(in: state)
                if step.isMultiple(of: 20) {
                    let accepted = moveSpace.filter { SpiderRules.applying($0, to: state) != nil }
                    #expect(Set(accepted) == Set(listed))
                    #expect(listed.count == Set(listed).count)
                }
                guard let next = sensibleMove(state, &random) else { break }
                state = try #require(SpiderRules.applying(next, to: state))
            }
        }
    }

    @Test func onlySameSuitRunsMoveTogether() throws {
        var random = SeededGenerator(seed: 1)
        let deck = random.shuffled(SpiderRules.SuitCount.two.deck)
        let mixed = [Card(.nine, .spades), Card(.eight, .hearts), Card(.seven, .hearts)]
        var columns = [Column(faceUp: mixed), Column(faceUp: [Card(.ten, .hearts)]), Column(faceUp: [Card(.eight, .spades)])]
        var rest = deck.filter { !columns.flatMap(\.faceUp).contains($0) }
        while columns.count < 10 { columns.append(Column(faceUp: [rest.removeLast()])) }
        let state = try #require(State(options: Options(suits: .two), columns: columns, stock: rest))
        #expect(SpiderRules.runLength(inColumn: 0, of: state) == 2)
        #expect(SpiderRules.applying(.move(from: 0, to: 1, count: 3), to: state) == nil)
        // O oito e o sete de copas vão sobre um nove de qualquer naipe; aqui, só o sete sobre o oito.
        #expect(SpiderRules.applying(.move(from: 0, to: 2, count: 1), to: state) != nil)
        #expect(SpiderRules.applying(.move(from: 0, to: 1, count: 1), to: state) == nil)
    }

    @Test func aFullRunLeavesTheTable() throws {
        let hidden = Card(.five, .spades, deck: 1)
        let state = position(columns: [
            Column(faceDown: [hidden], faceUp: run(.king, .two)),
            Column(faceUp: [Card(.ace, .spades)]),
        ])
        let next = try #require(SpiderRules.applying(.move(from: 1, to: 0, count: 1), to: state))
        #expect(next.completed.count == state.completed.count + 1)
        #expect(next.completed.last == run(.king, .ace))
        #expect(next.columns[0] == Column(faceUp: [hidden]))
        #expect(next.columns[1].isEmpty)
        try checkPosition(next)
    }

    /// Uma carta que sai do monte também completa a sequência.
    @Test func dealingCanCompleteARun() throws {
        let ace = Card(.ace, .spades)
        // Rei a dois na primeira coluna, um seis em cada uma das outras, e o ás é a próxima carta do monte.
        let columns = [Column(faceUp: run(.king, .two))]
            + (0..<7).map { Column(faceUp: [Card(.six, .spades, deck: $0 + 1)]) }
            + (1...2).map { Column(faceUp: [Card(.four, .spades, deck: $0)]) }
        let shown = Set(columns.flatMap(\.faceUp) + [ace])
        let stock = SpiderRules.SuitCount.one.deck.filter { !shown.contains($0) } + [ace]
        let state = try #require(State(columns: columns, stock: stock))
        let next = try #require(SpiderRules.applying(.deal, to: state))
        #expect(next.completed == [run(.king, .ace)])
        #expect(next.columns[0].isEmpty)
        #expect(next.stock.count == state.stock.count - 10)
        try checkPosition(next)
    }

    @Test func dealingNeedsFullColumns() throws {
        let columns = [Column(faceDown: run(.king, .two), faceUp: [Card(.ace, .spades)])]
        let state = position(columns: columns, stock: 10)
        #expect(state.cardsInColumns >= 10 && state.columns.contains(where: \.isEmpty))
        #expect(SpiderRules.applying(.deal, to: state) == nil)
        let relaxed = position(Options(dealOntoEmpty: true), columns: columns, stock: 10)
        #expect(SpiderRules.applying(.deal, to: relaxed) != nil)
    }

    /// Com menos de dez cartas na mesa não dá para encher as colunas, então distribuir continua valendo.
    @Test func dealingIsAllowedWhenColumnsCannotBeFilled() throws {
        let columns = [Column(faceUp: run(.king, .queen))]
        let used = Set(columns.flatMap(\.faceUp))
        let rest = run(.king, .ace).filter { !used.contains($0) } + run(.king, .ace, deck: 1)
        let completed = (2..<8).map { run(.king, .ace, deck: $0) }
        let state = try #require(State(
            columns: columns + Array(repeating: Column(), count: 9), stock: rest, completed: completed))
        #expect(state.cardsInColumns == 2)
        let next = try #require(SpiderRules.applying(.deal, to: state))
        #expect(next.stock.count == rest.count - 10)
    }

    @Test func theLastRunWinsTheGame() throws {
        let state = position(columns: [Column(faceUp: run(.king, .two)), Column(faceUp: [Card(.ace, .spades)])])
        #expect(state.completed.count == 7)
        #expect(SpiderRules.status(of: state) == .playing)
        let end = try #require(SpiderRules.applying(.move(from: 1, to: 0, count: 1), to: state))
        #expect(SpiderRules.status(of: end) == .finished(.solved))
    }

    @Test func oneClickPrefersTheSameSuit() {
        let state = position(Options(), columns: [
            Column(faceUp: [Card(.nine, .spades)]),
            Column(faceUp: [Card(.ten, .spades)]),
            Column(faceUp: run(.queen, .ten, deck: 1)),
        ])
        // Entre dois dez do mesmo naipe, o da sequência mais longa.
        #expect(SpiderRules.bestMove(forRunAt: Card(.nine, .spades), in: state) == .move(from: 0, to: 2, count: 1))
        // Uma coluna inteira não passeia para uma vazia.
        #expect(SpiderRules.bestMove(forRunAt: Card(.queen, .spades, deck: 1), in: state) == nil)
    }

    @Test func rejectsImpossibleStates() {
        #expect(State(columns: []) == nil)
        #expect(State(columns: Array(repeating: Column(), count: 10)) == nil, "faltam cartas")
    }
}
