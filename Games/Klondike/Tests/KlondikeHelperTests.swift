import CardCore
import KlondikeRules
import SuiteCore
import Testing

@Suite struct DestinationTests {
    @Test func runsAndDestinations() {
        let state = position(columns: [
            Column(faceDown: [card(.two, .spades)], faceUp: [card(.six, .hearts), card(.five, .clubs)]),
            up(card(.seven, .clubs)), up(card(.seven, .spades)),
        ], waste: [card(.nine, .clubs), card(.ace, .clubs)])
        #expect(KlondikeRules.run(startingAt: card(.six, .hearts), in: state)! == (.tableau(0), 2))
        #expect(KlondikeRules.run(startingAt: card(.two, .spades), in: state) == nil, "virada para baixo")
        #expect(KlondikeRules.run(startingAt: card(.nine, .clubs), in: state) == nil, "coberta no descarte")
        #expect(KlondikeRules.run(startingAt: state.stock[0], in: state) == nil)
        #expect(KlondikeRules.destinations(forRunAt: card(.six, .hearts), in: state) == [.tableau(1), .tableau(2)])
        #expect(KlondikeRules.bestMove(forRunAt: card(.six, .hearts), in: state) == move(.tableau(0), .tableau(1), 2))
        #expect(KlondikeRules.bestMove(forRunAt: card(.ace, .clubs), in: state) == move(.waste, .foundation(.clubs)))
    }

    @Test func foundationBeforeTableau() {
        let state = position(columns: [up(card(.two, .hearts)), up(card(.three, .clubs))], ranks: [0, 0, 1, 0])
        #expect(KlondikeRules.destinations(forRunAt: card(.two, .hearts), in: state)
            == [.foundation(.hearts), .tableau(1)])
        #expect(KlondikeRules.bestMove(forRunAt: card(.two, .hearts), in: state)
            == move(.tableau(0), .foundation(.hearts)))
    }

    @Test func noPointlessKingShuffle() {
        let full = position(columns: [up(card(.king, .clubs), card(.queen, .hearts))])
        #expect(KlondikeRules.bestMove(forRunAt: card(.king, .clubs), in: full) == nil)
        #expect(!KlondikeRules.destinations(forRunAt: card(.king, .clubs), in: full).isEmpty, "mas é legal")
        let hiding = position(columns: [Column(faceDown: [card(.two, .spades)], faceUp: [card(.king, .clubs)])])
        #expect(KlondikeRules.bestMove(forRunAt: card(.king, .clubs), in: hiding) == move(.tableau(0), .tableau(1)))
    }
}

@Suite struct SafeAutoMoveTests {
    let five = card(.five, .hearts)

    @Test func bothOppositeFoundationsAtRankMinusOne() {
        let safe = position(columns: [up(five)], ranks: [4, 0, 4, 4])
        #expect(KlondikeRules.safeAutoMove(in: safe) == move(.tableau(0), .foundation(.hearts)))
        for short in [[3, 0, 4, 4], [4, 0, 4, 3]] {
            #expect(KlondikeRules.safeAutoMove(in: position(columns: [up(five)], ranks: short)) == nil)
        }
    }

    @Test func acesAndTwosAreAlwaysSafe() {
        let state = position(columns: [up(card(.two, .hearts)), up(card(.ace, .spades))], ranks: [0, 0, 1, 0])
        #expect(KlondikeRules.safeAutoMove(in: state) == move(.tableau(1), .foundation(.spades)), "a menor primeiro")
    }

    @Test func wasteOnlyWhenDrawingOne() {
        let ace = card(.ace, .spades)
        #expect(KlondikeRules.safeAutoMove(in: position(waste: [ace])) == move(.waste, .foundation(.spades)))
        #expect(KlondikeRules.safeAutoMove(in: position(Options(draw: .three), waste: [ace])) == nil)
    }
}

@Suite struct FinishingTests {
    @Test func constructedEnding() {
        let state = position(columns: [
            up(card(.king, .hearts), card(.queen, .spades), card(.jack, .hearts)),
            up(card(.king, .spades), card(.queen, .hearts), card(.jack, .spades)),
            up(card(.king, .clubs)), up(card(.king, .diamonds)),
        ], ranks: [12, 12, 10, 10])
        let moves = KlondikeRules.finishingMoves(in: state)
        #expect(moves.count == 8)
        #expect(play(moves, on: state).map(KlondikeRules.status) == .finished(.solved))
    }

    /// Posições sem cartas escondidas, obtidas descendo cartas das fundações ao acaso.
    @Test func randomEndings() {
        let start = position(columns: Suit.allCases.map { up(card(.king, $0)) }, ranks: [12, 12, 12, 12])
        var checked = 0
        var longest = 0
        for seed in 0..<100 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            var state = start
            for _ in 0..<200 {
                let options = KlondikeRules.legalMoves(in: state).filter {
                    if case .move(_, .tableau, _) = $0 { true } else { false }
                }
                guard let next = random.element(of: options) else { break }
                state = play([next], on: state)!
                let moves = KlondikeRules.finishingMoves(in: state)
                #expect(moves.count == 52 - state.foundations.joined().count)
                #expect(play(moves, on: state).map(KlondikeRules.status) == .finished(.solved))
                checked += 1
                longest = max(longest, moves.count)
            }
        }
        print("finishingMoves: \(checked) posições, a mais longa com \(longest) jogadas")
        #expect(checked > 1000 && longest > 20)
    }

    @Test func emptyWhenNotApplicable() {
        #expect(KlondikeRules.finishingMoves(in: position(ranks: [13, 13, 13, 13])).isEmpty)
        #expect(KlondikeRules.finishingMoves(in: position(ranks: [13, 13, 13, 12])).isEmpty, "monte")
        let hidden = position(
            columns: [Column(faceDown: [card(.king, .spades)], faceUp: [card(.queen, .spades)])],
            ranks: [13, 13, 13, 11])
        #expect(KlondikeRules.finishingMoves(in: hidden).isEmpty)
        let waste = position(ranks: [13, 13, 13, 12], waste: [card(.king, .spades)])
        #expect(KlondikeRules.finishingMoves(in: waste).isEmpty)
    }
}
