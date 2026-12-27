import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import CopasRules

@Suite struct RulesTests {
    @Test(arguments: everyVariant) func followsTheContract(options: Options) throws {
        for seed in 0..<4 as Range<UInt64> {
            try checkRules(CopasRules.self, options: options, seed: seed, maxMoves: 500, choose: legalMoves, invariant: { state in
                #expect(state.allCards.count == 52 && Set(state.allCards) == Set([Card].decks()))
                #expect(state.phase != .play || !CopasRules.legalCards(in: state).isEmpty)
                guard state.phase == .over else { return }
                let jack = options.jackOfDiamonds ? -10 : 0
                #expect(state.handPoints.reduce(0, +) == 26 + jack)
                let moon = options.moon == .othersGain ? 78 : -26
                #expect(state.results.last!.points.reduce(0, +) == (state.results.last!.moonSeat == nil ? 26 : moon) + jack)
                #expect(state.scores == (0..<4).map { seat in state.results.reduce(0) { $0 + $1.points[seat] } })
            })
        }
    }

    @Test func seedIsStableForever() throws {
        let state = try CopasRules.newGame(options: .standard, seed: 2026)
        #expect(state.hands.map { $0.map(\.description).joined(separator: " ") } == stableHands)
    }

    // MARK: Troca

    @Test func cardsMoveOnlyWhenEveryoneHasChosen() throws {
        for (hand, offset) in [(1, 1), (2, 3), (3, 2)] {
            var state = try CopasRules.newGame(options: .standard, seed: 3)
            state.handNumber = hand
            #expect(state.passOffset == offset)
            let before = state.hands
            for seat in 0..<4 {
                #expect(CopasRules.seatToMove(in: state) == Seat(seat) && state.hands == before)
                state = try #require(state.after(.pass(Array(before[seat].prefix(3)))))
            }
            #expect(state.phase == .play && state.hands.allSatisfy { $0.count == 13 })
            for seat in 0..<4 {
                #expect(before[seat].prefix(3).allSatisfy(state.hands[(seat + offset) % 4].contains))
                #expect(before[seat].dropFirst(3).allSatisfy(state.hands[seat].contains))
            }
            #expect(state.hands[state.turn].contains(.twoOfClubs))
        }
    }

    @Test func passingOrderAndRefusals() throws {
        var state = try CopasRules.newGame(options: .standard, seed: 3)
        let hand = state.hands[0]
        #expect(state.after(.pass(Array(hand.prefix(2)))) == nil)
        #expect(state.after(.pass([hand[0], hand[0], hand[1]])) == nil)
        #expect(state.after(.pass(Array(state.hands[1].prefix(3)))) == nil)
        #expect(state.after(.play(hand[0])) == nil && state.after(.nextHand) == nil)
        state.handNumber = 4
        #expect(state.passOffset == 0)
        #expect(try CopasRules.newGame(options: Options(passes: false), seed: 3).phase == .play)
    }

    // MARK: Vazas

    @Test func theTwoOfClubsOpensAndSuitIsFollowed() throws {
        let start = try #require(State(options: .standard, hands: [
            cards("2c 5c 9c Kc 3d 7d Jd 4h 8h Qh 2s 6s 10s"), cards("3c 6c 10c Ac 4d 8d Qd 5h 9h Kh 3s 7s Js"),
            cards("4c 7c Jc 5d 9d Kd 2h 6h 10h Ah 4s 8s Qs"), cards("8c Qc 2d 6d 10d Ad 3h 7h Jh 5s 9s Ks As"),
        ]))
        #expect(CopasRules.legalCards(in: start) == cards("2c"))
        let led = try #require(start.after(.play(.twoOfClubs)))
        #expect(led.turn == 1 && CopasRules.legalCards(in: led) == cards("3c 6c 10c Ac"))
        let done = try #require(led.after(.play(cards("Ac")[0]), .play(cards("4c")[0]), .play(cards("Qc")[0])))
        #expect(done.turn == 1 && done.tricks.count == 2 && done.tricks[0].winner == 1)
        // Copas fechadas: não se abre com elas.
        #expect(CopasRules.legalCards(in: done) == start.hands[1].filter { $0.suit != .hearts && $0 != cards("Ac")[0] })
    }

    /// Quem só tem um naipe diferente do que abriu: a primeira vaza segura os pontos, se houver outra carta.
    @Test func penaltiesOnTheFirstTrick() throws {
        let hands = [
            cards("2c 3c 4c 5c 6c 7c 8c 9c 10c Jc Qc Kc Ac"), cards("Qs 2h 3h 4h 5h 6h 7h 8h 9h 10h Jh Qh 2d"),
            cards("2s 3s 4s 5s 6s 7s 8s 9s 10s Js Ks As Kh"), cards("3d 4d 5d 6d 7d 8d 9d 10d Jd Qd Kd Ad Ah"),
        ]
        let held = try #require(State(options: .standard, hands: hands)?.after(.play(.twoOfClubs)))
        #expect(CopasRules.legalCards(in: held) == cards("2d"))
        let free = try #require(State(options: Options(pointsOnFirstTrick: true), hands: hands)?.after(.play(.twoOfClubs)))
        #expect(CopasRules.legalCards(in: free).count == 13)
        // Só pontos na mão: qualquer uma serve.
        let onlyHearts = try #require(State(options: .standard, hands: oneSuitEach)?
            .after(.play(.twoOfClubs), .play(cards("2s")[0])))
        #expect(CopasRules.legalCards(in: onlyHearts).count == 13)
    }

    @Test func whatOpensHearts() throws {
        func broken(_ options: Options, _ second: String) throws -> Bool {
            let start = try #require(State(options: options, hands: oneSuitEach))
            return try #require(start.after(.play(.twoOfClubs), .play(cards(second)[0]))).isHeartsBroken
        }
        let loose = Options(pointsOnFirstTrick: true), queen = Options(pointsOnFirstTrick: true, queenBreaksHearts: true)
        #expect(try !broken(loose, "Qs") && broken(queen, "Qs") && !broken(queen, "Ks"))
    }

    // MARK: Pontos

    @Test func shootingTheMoon() throws {
        // Quem tem todos os paus leva as treze vazas.
        func finish(_ options: Options) throws -> State {
            var state = try #require(State(options: options, hands: oneSuitEach, scores: [30, 10, 20, 40]))
            while state.phase == .play {
                state = try #require(state.after(.play(CopasRules.legalCards(in: state)[0])))
            }
            return state
        }
        let gain = try finish(.standard)
        #expect(gain.results == [.init(points: [0, 26, 26, 26], moonSeat: 0)] && gain.scores == [30, 36, 46, 66])
        #expect(try finish(Options(moon: .selfLoses)).scores == [4, 10, 20, 40])
        #expect(try finish(Options(jackOfDiamonds: true)).scores == [20, 36, 46, 66])
        let over = try finish(Options(target: .short))
        #expect(over.isMatchOver && over.leaders == [0] && CopasRules.seatToMove(in: over) == nil)
        #expect(CopasRules.status(of: over) == .finished(.won(by: [Seat(0)])) && over.after(.nextHand) == nil)
        #expect(gain.after(.nextHand)?.passOffset == 3)
    }

    @Test func tiesShareTheVictory() throws {
        var state = try #require(State(options: .standard, hands: oneSuitEach))
        state.phase = .over
        state.scores = [12, 100, 12, 50]
        #expect(CopasRules.status(of: state) == .finished(.won(by: [Seat(0), Seat(2)])))
    }

    /// O motor em bits e as regras concordam em toda jogada, em todas as variantes.
    @Test(arguments: everyVariant) func engineMatchesTheRules(options: Options) throws {
        for seed in 0..<20 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            var state = try CopasRules.newGame(options: options, seed: seed)
            while state.phase == .pass { state = state.after(legalMoves(state, &random)!)! }
            var engine = CopasTable(CopasRules.observation(of: state, for: Seat(0))).engine
            for seat in 0..<4 { engine.hands[seat] = CopasEngine.mask(state.hands[seat]) }
            engine.turn = state.turn
            while state.phase == .play {
                let legal = CopasRules.legalCards(in: state)
                #expect(engine.turn == state.turn && engine.legal == CopasEngine.mask(legal))
                let options = [engine.evasiveCard(), engine.greedyCard()]
                #expect(options.allSatisfy { $0 & engine.legal != 0 && $0.nonzeroBitCount == 1 })
                let card = random.element(of: legal)!
                engine.play(CopasEngine.bit(card))
                state = state.after(.play(card))!
            }
            #expect(engine.isOver && (0..<4).map { engine.finalPoints[$0] } == state.results.last!.points)
        }
    }
}

private let stableHands = [
    "K♣ 3♦ 4♦ 5♦ 9♦ 10♦ Q♦ 10♠ K♠ 5♥ 6♥ 7♥ 10♥", "2♣ 5♣ 6♣ 10♣ Q♣ A♣ 7♦ J♦ 4♠ 7♠ Q♠ J♥ A♥",
    "3♣ 4♣ 7♣ 8♣ 9♣ 6♦ 8♦ K♦ 3♠ A♠ 2♥ 3♥ 8♥", "J♣ 2♦ A♦ 2♠ 5♠ 6♠ 8♠ 9♠ J♠ 4♥ 9♥ Q♥ K♥",
]
