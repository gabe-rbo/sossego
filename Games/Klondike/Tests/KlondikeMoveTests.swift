import CardCore
import Foundation
import KlondikeRules
import Testing

@Suite struct DealTests {
    @Test func dealShape() throws {
        for seed in 0..<50 as Range<UInt64> {
            let state = try KlondikeRules.newGame(options: Options(), seed: seed)
            #expect(Set(allCards(state)) == Set([Card].decks()))
            #expect(allCards(state).count == 52)
            #expect(state.stock.count == 24 && state.waste.isEmpty && state.passesUsed == 1)
            #expect(state.foundations == [[], [], [], []])
            #expect(state.tableau.map { $0.faceDown.count } == Array(0...6))
            #expect(state.tableau.allSatisfy { $0.faceUp.count == 1 })
            #expect(try KlondikeRules.newGame(options: Options(), seed: seed) == state)
            #expect(KlondikeRules.status(of: state) == .playing)
        }
        #expect(try KlondikeRules.newGame(options: Options(), seed: 1)
            != KlondikeRules.newGame(options: Options(), seed: 2))
    }

    /// Se mudar, partidas salvas pela semente mudam: aumente `rulesVersion`.
    @Test func pinnedDeal() throws {
        let state = try KlondikeRules.newGame(options: Options(), seed: 2026)
        #expect(state.tableau.map { $0.faceUp[0].description }.joined(separator: " ") == "4♥ 2♦ 5♠ 9♠ J♠ 2♥ 9♣")
        #expect(state.stock.prefix(5).map(\.description).joined(separator: " ") == "5♦ 3♦ 5♥ K♠ 9♦")
    }
}

@Suite struct TableauAndFoundationTests {
    @Test func stackingRules() {
        let state = position(columns: [
            up(card(.eight, .spades)), up(card(.seven, .hearts)), up(card(.seven, .clubs)),
            up(card(.six, .diamonds)), up(card(.king, .hearts)),
        ])
        #expect(play([move(.tableau(1), .tableau(0))], on: state) != nil)
        #expect(play([move(.tableau(2), .tableau(0))], on: state) == nil, "mesma cor")
        #expect(play([move(.tableau(3), .tableau(0))], on: state) == nil, "pula um valor")
        #expect(play([move(.tableau(0), .tableau(1))], on: state) == nil, "ordem crescente")
        #expect(play([move(.tableau(4), .tableau(5))], on: state) != nil, "rei em coluna vazia")
        #expect(play([move(.tableau(0), .tableau(5))], on: state) == nil, "só rei em coluna vazia")
    }

    @Test func runsMoveTogetherAndFlipInTheSameMove() {
        let below = card(.two, .clubs)
        let run = [card(.nine, .hearts), card(.eight, .spades), card(.seven, .diamonds)]
        let state = position(columns: [Column(faceDown: [below], faceUp: run), up(card(.ten, .clubs))])
        let next = play([move(.tableau(0), .tableau(1), 3)], on: state)
        #expect(next?.tableau[0] == Column(faceUp: [below]))
        #expect(next?.tableau[1].faceUp == [card(.ten, .clubs)] + run)
        #expect(play([move(.tableau(0), .tableau(1), 2)], on: state) == nil, "a base não encaixa")
        #expect(play([move(.tableau(0), .tableau(1), 4)], on: state) == nil, "carta virada para baixo")
    }

    @Test func kingLedRunGoesToEmptyColumn() {
        let state = position(columns: [up(card(.king, .clubs), card(.queen, .hearts))])
        #expect(play([move(.tableau(0), .tableau(6), 2)], on: state) != nil)
        #expect(play([move(.tableau(0), .tableau(6), 1)], on: state) == nil)
    }

    @Test func foundations() {
        let state = position(columns: [
            up(card(.ace, .hearts)), up(card(.three, .clubs)), up(card(.four, .spades), card(.three, .diamonds)),
        ], ranks: [2, 0, 0, 2])
        #expect(play([move(.tableau(0), .foundation(.hearts))], on: state) != nil)
        #expect(play([move(.tableau(0), .foundation(.diamonds))], on: state) == nil, "naipe errado")
        #expect(play([move(.tableau(1), .foundation(.clubs))], on: state) != nil)
        #expect(play([move(.tableau(2), .foundation(.diamonds))], on: state) == nil, "fora de ordem")
        #expect(play([move(.tableau(2), .foundation(.spades), 2)], on: state) == nil, "duas de uma vez")
        #expect(play([move(.foundation(.clubs), .foundation(.spades))], on: state) == nil)
    }

    @Test func backFromFoundation() {
        let state = position(columns: [up(card(.three, .hearts))], ranks: [2, 0, 0, 0])
        let next = play([move(.foundation(.clubs), .tableau(0))], on: state)
        #expect(next?.tableau[0].faceUp == [card(.three, .hearts), card(.two, .clubs)])
        #expect(next?.foundation(.clubs) == [card(.ace, .clubs)])
        #expect(play([move(.foundation(.clubs), .tableau(0), 2)], on: state) == nil)
    }

    @Test func wasteToTableauAndFoundation() {
        let state = position(
            columns: [up(card(.five, .spades))], waste: [card(.ace, .clubs), card(.four, .hearts)])
        let next = play([move(.waste, .tableau(0)), move(.waste, .foundation(.clubs))], on: state)
        #expect(next?.waste == [])
        #expect(play([move(.waste, .tableau(0), 2)], on: state) == nil)
    }

    @Test func nonsenseIsRejected() {
        let state = position(columns: [up(card(.king, .clubs))], waste: [card(.ace, .clubs)])
        let bad = [
            move(.stock, .tableau(1)), move(.tableau(0), .stock), move(.tableau(0), .waste),
            move(.tableau(0), .tableau(0)), move(.tableau(7), .tableau(1)), move(.tableau(-1), .tableau(1)),
            move(.tableau(0), .tableau(7)), move(.tableau(0), .tableau(1), 0),
            move(.tableau(0), .tableau(1), -1), move(.tableau(0), .tableau(1), .max),
        ]
        for candidate in bad { #expect(KlondikeRules.applying(candidate, to: state) == nil, "\(candidate)") }
    }

    @Test func solved() {
        let almost = position(columns: [up(card(.king, .spades))], ranks: [13, 13, 13, 12])
        #expect(KlondikeRules.status(of: almost) == .playing)
        let done = play([move(.tableau(0), .foundation(.spades))], on: almost)!
        #expect(KlondikeRules.status(of: done) == .finished(.solved))
    }
}

@Suite struct StockTests {
    @Test(arguments: [1, 2]) func drawThreeWithFewCardsLeft(left: Int) throws {
        var state = try KlondikeRules.newGame(options: Options(draw: .three), seed: 5)
        // Restam só uma ou duas cartas no monte; as outras já estão no descarte.
        let dealt = state.stock
        state = State(
            options: state.options, stock: Array(dealt.prefix(left)),
            waste: Array(dealt.dropFirst(left)), tableau: state.tableau)!
        let next = try #require(play([.draw], on: state))
        #expect(next.stock.isEmpty)
        #expect(next.waste == state.waste + state.stock.reversed())
    }

    @Test func drawTakesOneOrThree() throws {
        for draw in KlondikeRules.DrawCount.allCases {
            let state = try KlondikeRules.newGame(options: Options(draw: draw), seed: 7)
            let next = play([.draw], on: state)!
            #expect(next.waste == state.stock.suffix(draw.rawValue).reversed())
            #expect(next.stock == state.stock.dropLast(draw.rawValue))
        }
    }

    @Test(arguments: allOptions) func recycleRestoresOrderAndRespectsLimit(options: Options) throws {
        var state = try KlondikeRules.newGame(options: options, seed: 11)
        #expect(play([.recycle], on: state) == nil, "monte cheio")
        var passes: [[[Card]]] = []
        for pass in 1...5 {
            var sequence: [[Card]] = []
            while let next = play([.draw], on: state) {
                state = next
                sequence.append(next.waste)
            }
            passes.append(sequence)
            #expect(state.passesUsed == pass)
            guard let next = play([.recycle], on: state) else { break }
            #expect(next.waste.isEmpty && next.stock.count == 24)
            state = next
        }
        #expect(passes.count == options.passLimit.maximum ?? 5)
        #expect(passes.allSatisfy { $0 == passes[0] })
    }

    @Test func emptyStockAndWaste() {
        let state = position(ranks: [13, 13, 13, 13])
        #expect(play([.draw], on: state) == nil)
        #expect(play([.recycle], on: state) == nil)
    }
}

@Suite struct PositionTests {
    @Test func codableRoundTripAndCorruption() throws {
        var state = try KlondikeRules.newGame(options: Options(draw: .three, passLimit: .three), seed: 3)
        state = play([.draw, .draw], on: state)!
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(State.self, from: data) == state)

        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["passesUsed"] = 4
        let corrupted = try JSONSerialization.data(withJSONObject: object)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(State.self, from: corrupted) }
    }

    @Test func initialiserValidates() {
        let good = position(columns: [up(card(.king, .clubs))])
        func build(
            stock: [Card]? = nil, foundations: [[Card]]? = nil, tableau: [Column]? = nil, passes: Int = 1
        ) -> State? {
            State(
                options: Options(passLimit: .one), stock: stock ?? good.stock,
                foundations: foundations ?? good.foundations, tableau: tableau ?? good.tableau,
                passesUsed: passes)
        }
        #expect(build() != nil)
        #expect(build(stock: Array(good.stock.dropLast())) == nil, "faltando carta")
        #expect(build(stock: good.stock.dropLast() + [good.stock[0]]) == nil, "repetida")
        #expect(build(stock: good.stock.dropLast() + [Card.joker(0)]) == nil, "coringa")
        #expect(build(tableau: Array(good.tableau.dropLast())) == nil, "seis colunas")
        #expect(build(passes: 0) == nil && build(passes: 2) == nil)
        let two = card(.two, .clubs)
        #expect(build(stock: good.stock.filter { $0 != two }, foundations: [[two], [], [], []]) == nil)
        var faceDownOnly = good.tableau
        faceDownOnly[0] = Column(faceDown: [card(.king, .clubs)])
        #expect(build(tableau: faceDownOnly) == nil)
        var badRun = good.tableau
        badRun[0] = up(card(.king, .clubs), two)
        #expect(build(stock: good.stock.filter { $0 != two }, tableau: badRun) == nil)
    }
}
