import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import TrucoRules

@Suite struct RulesTests {
    @Test(arguments: everyVariant) func followsTheContract(options: Options) throws {
        for seed in 0..<25 as Range<UInt64> {
            try checkRules(TrucoRules.self, options: options, seed: seed, maxMoves: 400, choose: { state, random in
                random.element(of: TrucoRules.legalMoves(in: state))
            }, invariant: { state in
                #expect(Set(state.allCards) == Set(options.cards) && state.allCards.count == options.cards.count)
                #expect(state.scores.allSatisfy { (0...12).contains($0) })
                #expect(TrucoRules.legalMoves(in: state).isEmpty == state.isMatchOver)
                #expect(TrucoRules.legalMoves(in: state).allSatisfy { TrucoRules.applying($0, to: state) != nil })
            })
        }
    }

    @Test func seedIsStableForever() throws {
        let state = try TrucoRules.newGame(options: .mineiro, seed: 2026)
        #expect(state.hands.map { $0.map(\.description).joined(separator: " ") } == stableHands)
        #expect(state.starter == stableStarter)
    }

    // MARK: Cartas

    @Test func mineiroOrder() {
        let order = cards("4h 5c 6c 7c Qc Jc Kc Ac 2c 3c") + [.joker(0)] + cards("7d As 7h 4c")
        let strengths = order.map { Options.mineiro.strength($0, vira: nil) }
        #expect(strengths == Array(0...14))
        #expect(Options.mineiro.strength(cards("7s")[0], vira: nil) == 3)
    }

    @Test func paulistaManilhasFollowTheVira() {
        let options = Options.paulista
        #expect(options.manilhaRank(vira: cards("7c")[0]) == .queen)
        #expect(options.manilhaRank(vira: cards("3c")[0]) == .four)
        #expect(cards("Kd Ks Kh Kc").map { options.strength($0, vira: cards("Jh")[0]) } == [11, 12, 13, 14])
        #expect(options.strength(cards("4c")[0], vira: cards("Jh")[0]) == 0)
        let clean = Options(manilhas: .vira, deck: .clean)
        #expect(clean.manilhaRank(vira: cards("3c")[0]) == .queen)
        #expect(clean.cards.count == 24)
        #expect(Options(deck: .clean).cards.count == 27)
        #expect(options.cards.count == 40)
    }

    // MARK: Vazas

    /// Toda combinação de vitórias e empates. 0 e 1 são lados; `nil` é empate.
    @Test(arguments: [
        ([0, 0], .won(0)), ([0, nil], .won(0)), ([0, 1, 0], .won(0)), ([0, 1, 1], .won(1)), ([0, 1, nil], .won(0)),
        ([1, 0, nil], .won(1)), ([nil, 0], .won(0)), ([nil, 1], .won(1)), ([nil, nil, 0], .won(0)),
        ([nil, nil, 1], .won(1)), ([nil, nil, nil], .tied), ([0], .undecided), ([nil], .undecided),
        ([0, 1], .undecided), ([nil, nil], .undecided),
    ] as [([Int?], TrucoRules.HandOutcome)])
    func handOutcome(tricks: [Int?], expected: TrucoRules.HandOutcome) {
        #expect(TrucoRules.outcome(of: tricks) == expected)
    }

    @Test func whoLeadsAfterATie() throws {
        for (rule, leader) in [(Options.TieLead.opener, 0), (.firstTier, 1), (.tier, 2)] {
            var options = Options.mineiro
            options.tieLead = rule
            // 1 e 2 empatam com três; 2 foi o último a empatar.
            let state = try #require(State(options: options, hands: hands("4h Kc 5c", "3c 4d 5d", "3d 6c 6d", "Qc 4s 5h")))
            let next = try #require(state.after(.play(0), .play(0), .play(0), .play(0)))
            #expect(next.finishedTricks[0].team == nil)
            #expect(next.turn == leader)
        }
    }

    @Test func partnersCanShareATrick() throws {
        let state = try #require(State(options: .mineiro, hands: hands("3h Kc 5c", "2c 4d 5d", "3d 6c 6d", "Qc 4s 5h")))
        let next = try #require(state.after(.play(0), .play(0), .play(0), .play(0)))
        #expect(next.finishedTricks[0].team == 0)
        #expect(next.turn == 0)
    }

    @Test func threeTiesScoreNothingOrGoToTheFirst() throws {
        for (rule, scores) in [(Options.AllTied.nobody, [0, 0]), (.first, [0, 2])] {
            var options = Options(table: .duel)
            options.allTied = rule
            let state = try #require(State(options: options, hands: hands("3c 2c Kc", "3d 2d Kd"), starter: 1))
            let end = try #require(state.after(.play(0), .play(0), .play(0), .play(0), .play(0), .play(0)))
            #expect(end.phase == .over)
            #expect(end.scores == scores)
        }
    }

    @Test func coveredCardsLoseAndStartInTheSecondTrick() throws {
        let state = try #require(State(options: Options(table: .duel), hands: hands("4h 4c 7h", "3d 5d 6d")))
        #expect(state.after(.play(0, covered: true)) == nil)
        let second = try #require(state.after(.play(0), .play(0)))
        // O adversário abriu; o zap coberto perde até para um cinco.
        let end = try #require(second.after(.play(0), .play(0, covered: true)))
        #expect(end.scores == [0, 2])
        var options = Options(table: .duel)
        options.allowsCovered = false
        let strict = try #require(State(options: options, hands: hands("4h 4c 7h", "3d 5d 6d")))
        #expect(strict.after(.play(0), .play(0), .play(0, covered: true)) == nil)
    }

    // MARK: Truco

    private func duel(_ options: Options = .mineiro, scores: [Int] = [0, 0]) throws -> State {
        var options = options
        options.table = .duel
        let vira = options.manilhas == .vira ? cards("5h")[0] : nil
        return try #require(State(options: options, hands: hands("4c 7h 3c", "4h 5c 6c"), vira: vira, scores: scores))
    }

    @Test(arguments: Options.Ladder.allCases) func climbsTheWholeLadder(ladder: Options.Ladder) throws {
        var state = try duel(Options(ladder: ladder))
        #expect(state.stake == ladder.values[0])
        for step in 1..<ladder.values.count {
            // Correr dá ao outro lado o que valia antes do pedido.
            state = try #require(state.after(.raise))
            #expect(state.pendingStake == ladder.values[step])
            let asker = (step - 1) % 2
            #expect(try #require(state.after(.run)).scores[asker] == ladder.values[step - 1])
            #expect(try #require(state.after(.accept)).stake == ladder.values[step])
        }
        #expect(state.after(.raise) == nil)
    }

    @Test func theSameSideCannotRaiseTwice() throws {
        let accepted = try #require(try duel().after(.raise, .accept))
        #expect(accepted.stake == 4)
        #expect(accepted.after(.raise) == nil)
        // Quem aceitou guarda o direito para a vez dele.
        let later = try #require(accepted.after(.play(2), .raise))
        #expect(later.pendingStake == 6)
        #expect(TrucoRules.seatToMove(in: later) == Seat(0))
    }

    @Test func onlyRaisesWhenItMatters() throws {
        // Com 8 pontos, um truco de 4 já dá a partida: não há como pedir seis.
        let state = try duel(scores: [8, 0])
        let trucado = try #require(state.after(.raise, .accept, .play(0)))
        #expect(trucado.raiseStep(for: 1) == 2)
        let mine = try #require(try duel(scores: [0, 8]).after(.raise, .accept, .play(0)))
        #expect(mine.raiseStep(for: 1) == nil)
    }

    @Test func theNextOpponentAnswersAndTheHumanSpeaksForTheirSide() throws {
        let hands = hands("4h 5h 6h", "4d 5d 6d", "4s 5s 6s", "Qc Kc Jc")
        for (caller, answering) in [(0, 1), (1, 0), (2, 3), (3, 0)] {
            let state = try #require(State(options: .mineiro, hands: hands, starter: caller))
            #expect(TrucoRules.seatToMove(in: try #require(state.after(.raise))) == Seat(answering))
        }
    }

    // MARK: Regras da casa

    @Test func threeAndHalfOnlyWithFixedManilhas() throws {
        #expect(Options(threeAndHalf: true).cards.count == 41)
        #expect(Options(deck: .clean, threeAndHalf: true).cards.count == 28)
        #expect(Options(manilhas: .vira, threeAndHalf: true).cards.count == 40)
        #expect(!Options(threeAndHalf: true).isManilha(.joker(0), vira: nil))
        let state = try #require(State(
            options: Options(table: .duel, threeAndHalf: true), hands: [[.joker(0)] + cards("3c 5c"), cards("3d 7d 6c")]))
        #expect(try #require(state.after(.play(0), .play(0))).finishedTricks[0].team == 0)
        #expect(try #require(state.after(.play(0), .play(1))).finishedTricks[0].team == 1)
    }

    @Test func withoutTheSpecialHandTheOtherSideMayRaise() throws {
        let state = try duel(Options(hasSpecialHand: false), scores: [10, 3])
        #expect(state.phase == .play && state.specialTeams.isEmpty)
        // Quem já ganharia com a mão simples não tem por que trucar; o outro lado pode.
        #expect(state.after(.raise) == nil)
        let raised = try #require(state.after(.play(2), .raise))
        #expect(raised.pendingStake == 4)
        #expect(try duel(Options(hasSpecialHand: false), scores: [10, 10]).isIron)
    }

    @Test func bestOfThreeGoesOnAfterTwelve() throws {
        let first = try duel(Options(length: .bestOfThree), scores: [10, 0])
        let end = try #require(first.after(.accept, .play(0), .play(0), .play(0), .play(0)))
        #expect(end.isGameOver && !end.isMatchOver && end.games == [1, 0] && end.scores == [12, 0])
        #expect(TrucoRules.status(of: end) == .playing)
        let next = try #require(end.after(.nextHand))
        #expect(next.scores == [0, 0] && next.games == [1, 0] && next.phase == .play)
        // Uma partida só acaba nos doze.
        let single = try #require(try duel(scores: [10, 0]).after(.accept, .play(0), .play(0), .play(0), .play(0)))
        #expect(single.isMatchOver && single.after(.nextHand) == nil)
    }

    // MARK: Mãos especiais

    @Test func specialHandPlaysForFourOrGivesTwo() throws {
        let state = try duel(scores: [10, 3])
        #expect(state.phase == .special && state.specialTeam == 0)
        #expect(state.after(.raise) == nil)
        #expect(state.after(.play(0)) == nil)
        #expect(try #require(state.after(.run)).scores == [10, 5])
        let playing = try #require(state.after(.accept))
        #expect(playing.stake == 4)
        #expect(playing.after(.raise) == nil)
        #expect(try #require(playing.after(.play(0))).after(.raise) == nil)
    }

    @Test func paulistaSpecialHandIsAtEleven() throws {
        #expect(try duel(.paulista, scores: [10, 3]).phase == .play)
        let state = try duel(.paulista, scores: [3, 11])
        #expect(state.phase == .special && TrucoRules.seatToMove(in: state) == Seat(1))
        #expect(try #require(state.after(.run)).scores == [4, 11])
        #expect(try #require(state.after(.accept)).stake == 3)
    }

    @Test func ironHandIsBlindAndDecidesTheMatch() throws {
        let state = try duel(scores: [10, 10])
        #expect(state.phase == .play && state.isIron)
        #expect(state.after(.raise) == nil)
        #expect(TrucoRules.observation(of: state, for: Seat(0)).hand == nil)
        let end = try #require(state.after(.play(0), .play(0), .play(0), .play(0)))
        #expect(end.winner == 0)
        #expect(TrucoRules.status(of: end) == .finished(.won(by: [Seat(0)])))
        var open = Options.mineiro
        open.isIronBlind = false
        #expect(TrucoRules.observation(of: try duel(open, scores: [10, 10]), for: Seat(0)).hand != nil)
    }

    @Test func partnersSeeEachOtherOnlyInTheSpecialHand() throws {
        let hands = hands("4h 5h 6h", "4d 5d 6d", "4s 5s 6s", "Qc Kc Jc")
        func seen(_ seat: Int, _ options: Options, _ scores: [Int]) throws -> [Card]? {
            let state = try #require(State(options: options, hands: hands, scores: scores))
            return TrucoRules.observation(of: state, for: Seat(seat)).partnerHand
        }
        #expect(try seen(0, .mineiro, [10, 0]) == hands[2])
        #expect(try seen(2, .mineiro, [10, 0]) == hands[0])
        #expect(try seen(1, .mineiro, [10, 0]) == nil)
        #expect(try seen(0, .mineiro, [8, 0]) == nil)
        #expect(try seen(0, .mineiro, [10, 10]) == nil)
        #expect(try seen(0, Options(showsPartner: false), [10, 0]) == nil)
    }

    @Test func coveredCardsStayHidden() throws {
        let state = try #require(State(options: Options(table: .duel), hands: hands("3c 4c 7h", "4h 5d 6d")))
        let next = try #require(state.after(.play(0), .play(0), .play(0, covered: true)))
        let play = TrucoRules.observation(of: next, for: Seat(1)).tricks[1].plays[0]
        #expect(play.isCovered && play.card == nil)
        #expect(TrucoRules.observation(of: next, for: Seat(0)).tricks[1].plays[0].card == cards("4c")[0])
    }
}
