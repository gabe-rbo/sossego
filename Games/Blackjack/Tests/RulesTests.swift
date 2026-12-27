import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import BlackjackRules

@Suite struct RulesTests {
    @Test(arguments: everyVariant) func followsTheContract(options: Options) throws {
        for seed in 0..<20 as Range<UInt64> {
            try checkRules(BlackjackRules.self, options: options, seed: seed, maxMoves: 600, choose: { state, random in
                random.element(of: BlackjackRules.legalMoves(in: state))
            }, invariant: { state in
                let all = state.allCards
                #expect(all.count == options.decks * 52 && Set(all).count == all.count)
                let moves = BlackjackRules.legalMoves(in: state)
                #expect(moves.allSatisfy { BlackjackRules.applying($0, to: state) != nil })
                #expect(moves.isEmpty == state.isMatchOver)
                #expect(state.players.allSatisfy { $0.chips >= 0 })
                if state.phase == .play, let hand = state.hand { #expect(hand.cards.count >= 2 && hand.value.total < 21) }
            })
        }
    }

    @Test func seedIsStableForever() throws {
        let state = try #require(try BlackjackRules.newGame(options: Options(players: 1), seed: 2026).after(.bet(50)))
        #expect("\(state.players[0].hands[0].cards) \(state.dealer)" == "[J♥'1, 5♦'5] [6♠'4, 4♠'4]")
    }

    @Test func handValues() {
        #expect(value("A K").total == 21 && value("A K").isSoft && value("A A").total == 12 && value("A 6 K").total == 17)
        #expect(!value("A 6 K").isSoft && value("K Q 2").isBust && value("A A 9").total == 21 && value("J Q").total == 20)
        #expect(cards("A Q").isNatural && !cards("7 7 7").isNatural)
    }

    @Test func bets() throws {
        let state = try State.table("10 10 10 10", chips: [255])
        for amount in [0, 5, 15, 260, -10] { #expect(state.after(.bet(amount)) == nil) }
        #expect(state.after(.hit) == nil && BlackjackRules.maxBet(in: state) == 250)
        let dealt = try #require(state.after(.bet(250)))
        #expect(dealt.players[0].chips == 5 && dealt.total(0) == 255 && dealt.isHoleHidden && dealt.shownDealer.count == 1)
        #expect(!BlackjackRules.canDouble(in: dealt) && !BlackjackRules.canSplit(in: dealt))
        #expect(BlackjackRules.maxBet(in: try State.table("10 10 10 10")) == 500)
    }

    @Test func winLosePush() throws {
        func net(_ next: String, _ moves: Move...) throws -> Int {
            let end = try #require(try State.table(next).after([.bet(100)] + moves))
            #expect(end.phase == .over && end.players[0].chips == 1000 + end.players[0].net)
            return end.players[0].net
        }
        // Jogador, banca, jogador, banca.
        #expect(try net("10 10 9 8", .stand) == 100)
        #expect(try net("10 10 8 9", .stand) == -100)
        #expect(try net("10 10 8 8", .stand) == 0)
        #expect(try net("10 10 6 6 K", .hit) == -100)
        #expect(try net("10 10 6 6 K", .stand) == 100)
        #expect(try net("A 9 K 9") == 150)
        #expect(try net("5 6 6 10 10 10", .double) == 200)
        #expect(try net("10 10 6 9", .surrender) == -50)
        // O 21 para sozinho, e a banca joga.
        #expect(try net("10 10 5 7 6", .hit) == 100)
    }

    @Test func payouts() throws {
        let six = try #require(try State.table("A 9 K 9", options: Options(players: 1, payout: .sixToFive)).after(.bet(50)))
        #expect(six.players[0].net == 60)
        #expect(Options.Payout.threeToTwo.prize(10) == 15 && Options.Payout.sixToFive.prize(10) == 12)
    }

    @Test func softSeventeen() throws {
        let next = "10 6 8 A 4"
        let stands = try #require(try State.table(next).after(.bet(100), .stand))
        #expect(stands.dealer.count == 2 && stands.players[0].net == 100)
        let hits = try #require(try State.table(next, options: Options(players: 1, hitsSoft17: true)).after(.bet(100), .stand))
        #expect(hits.dealer.count == 3 && hits.players[0].net == -100)
    }

    @Test func splitting() throws {
        let state = try #require(try State.table("8 6 8 10 3 2 10 9 10").after(.bet(100)))
        #expect(BlackjackRules.canSplit(in: state))
        let split = try #require(state.after(.split))
        #expect(split.players[0].hands.map(\.cards.count) == [2, 1] && split.players[0].chips == 800)
        // Onze na primeira metade: dobra. A segunda recebe a carta dela só então.
        #expect(split.hand?.value.total == 11 && BlackjackRules.canDouble(in: split))
        let doubled = try #require(split.after(.double))
        #expect(doubled.handIndex == 1 && doubled.hand?.cards.count == 2 && doubled.hand?.value.total == 18)
        let end = try #require(doubled.after(.stand))
        #expect(end.phase == .over && end.players[0].hands.map(\.bet) == [200, 100])

        let strict = try State.table("8 6 8 10 3", options: Options(players: 1, doublesAfterSplit: false)).after(.bet(100), .split)
        #expect(!BlackjackRules.canDouble(in: try #require(strict)))
    }

    @Test func resplittingStopsAtTheLimit() throws {
        let next = "8 6 8 10 8 8 8 8"
        let four = try #require(try State.table(next).after(.bet(10), .split, .split, .split))
        #expect(four.players[0].hands.count == 4 && four.after(.split) == nil)
        let two = try #require(try State.table(next, options: Options(players: 1, maxHands: 2)).after(.bet(10), .split))
        #expect(two.after(.split) == nil)
        // Figuras diferentes valem o mesmo e se dividem.
        #expect(BlackjackRules.canSplit(in: try #require(try State.table("K 6 J 10").after(.bet(10)))))
    }

    /// Ases divididos recebem uma carta cada, e um dez ali é só 21: empata com o 21 da banca e não ganha 3 para 2.
    @Test func splitAces() throws {
        let end = try #require(try State.table("A 6 A 10 K 5 5").after(.bet(100), .split))
        #expect(end.phase == .over && end.players[0].hands.map(\.outcome) == [.push, .loss])
        let win = try #require(try State.table("A 10 A 9 K Q").after(.bet(100), .split))
        #expect(win.players[0].net == 200)
    }

    @Test func insurance() throws {
        let state = try #require(try State.table("10 A 9 K").after(.bet(100)))
        #expect(state.phase == .insurance && state.after(.stand) == nil)
        #expect(state.after(.insure(true))?.players[0].net == 0)
        #expect(state.after(.insure(false))?.players[0].net == -100)
        let safe = try #require(try State.table("10 A 9 6").after(.bet(100), .insure(true)))
        #expect(safe.phase == .play && safe.hasPeeked && safe.isHoleHidden)
        // Dezenove contra ás e seis, que é 17: ganha a aposta e perde o seguro.
        #expect(safe.after(.stand)?.players[0].net == 50)
        // Blackjack com seguro contra blackjack rende a própria aposta.
        #expect(try State.table("K A A K").after(.bet(100), .insure(true))?.players[0].net == 100)
        #expect(try State.table("10 A 9 K", options: Options(players: 1, insures: false)).after(.bet(100))?.phase == .over)
        let broke = try #require(try State.table("10 A 9 6", chips: [100]).after(.bet(100)))
        #expect(broke.after(.insure(true)) == nil && broke.after(.insure(false)) != nil)
    }

    /// Com carta fechada, o blackjack da banca só leva a aposta simples; sem ela, leva tudo o que se pôs.
    @Test func dealerBlackjack() throws {
        let american = try #require(try State.table("8 10 8 A").after(.bet(100)))
        #expect(american.phase == .over && american.players[0].net == -100)
        let european = Options(players: 1, holeCard: false)
        let state = try #require(try State.table("8 10 8 2 3 A", options: european).after(.bet(100)))
        #expect(state.phase == .play && state.dealer.count == 1 && !state.isHoleHidden)
        let end = try #require(state.after(.split, .stand, .stand))
        #expect(end.dealer.isNatural && end.players[0].net == -200)
        // Um blackjack espera a banca mostrar a segunda carta.
        #expect(try State.table("A 10 K A", options: european).after(.bet(100))?.players[0].net == 0)
        #expect(try State.table("A 10 K 5", options: european).after(.bet(100))?.players[0].net == 150)
    }

    /// A banca não compra carta se já não há quem vencer.
    @Test func theDealerStopsWhenNobodyIsLeft() throws {
        let bust = try #require(try State.table("10 10 6 2 K").after(.bet(100), .hit))
        #expect(bust.dealer.count == 2 && bust.players[0].hands[0].outcome == .bust)
    }

    @Test func doublingLimits() throws {
        func canDouble(_ next: String, _ doubling: Options.Doubling) throws -> Bool {
            BlackjackRules.canDouble(in: try #require(try State.table(next, options: Options(players: 1, doubling: doubling)).after(.bet(10))))
        }
        #expect(try canDouble("5 6 3 6", .any) && !canDouble("5 6 3 6", .nineToEleven))
        #expect(try canDouble("5 6 4 6", .nineToEleven) && !canDouble("5 6 4 6", .tenOrEleven))
        #expect(try canDouble("5 6 6 6", .tenOrEleven))
    }

    @Test func theOrderRotatesAndSkipsWhoIsOut() throws {
        var state = try State.table("10 10 10 10 9 9 9 10", options: Options(players: 3), chips: [1000, 5, 1000])
        #expect(state.after(.bet(10))?.turn == 2)
        state = try #require(state.after(.bet(10), .bet(10), .stand, .stand))
        #expect(state.phase == .over && state.players[1].hands.isEmpty)
        let next = try #require(state.after(.nextRound))
        #expect(next.first == 2 && next.turn == 2 && next.after(.bet(10))?.turn == 0)
    }

    @Test func theMatchEnds() throws {
        func over(_ chips: [Int], round: Int = 1) throws -> State {
            var options = Options(rounds: 10)
            options.players = chips.count
            var state = try BlackjackRules.newGame(options: options, seed: 1)
            for (seat, chips) in chips.enumerated() { state.players[seat].chips = chips }
            (state.phase, state.roundNumber) = (.over, round)
            return state
        }
        #expect(try !over([500, 700]).isMatchOver && over([500, 700], round: 10).isMatchOver)
        #expect(BlackjackRules.status(of: try over([500, 700, 700], round: 10)) == .finished(.won(by: [Seat(1), Seat(2)])))
        #expect(BlackjackRules.status(of: try over([500, 0, 5])) == .finished(.won(by: [Seat(0)])))
        #expect(BlackjackRules.status(of: try over([5, 700, 700])) == .finished(.won(by: [Seat(1), Seat(2)])))
        #expect(try #require(BlackjackRules.seating([0, 1], in: try over([5, 700, 700]))).isMatchOver == false)
        // Sozinho, ganha quem sai com mais do que trouxe.
        #expect(BlackjackRules.status(of: try over([1100], round: 10)) == .finished(.won(by: [Seat(0)])))
        #expect(BlackjackRules.status(of: try over([1000], round: 10)) == .finished(.draw))
        #expect(BlackjackRules.status(of: try over([0])) == .finished(.lost))
    }

    /// No fim, a aposta perdida não conta como ficha de quem a perdeu.
    @Test func lostBetsDoNotCountAtTheEnd() throws {
        // Lugar 0, lugar 1, banca: 10+6 contra 10+9 e a banca com 17.
        var state = try State.table("10 10 10 6 9 7", options: Options(players: 2, rounds: 10), chips: [600, 400])
        state.roundNumber = 10
        let playing = try #require(state.after(.bet(400), .bet(100)))
        #expect(playing.total(0) == 600 && playing.leaders == [0])
        let end = try #require(playing.after(.stand, .stand))
        #expect(end.players.map(\.chips) == [200, 500] && end.leaders == [1])
        #expect(BlackjackRules.status(of: end) == .finished(.won(by: [Seat(1)])))
    }

    @Test func presetsKeepWhatIsNotARule() {
        let mine = Options(level: .forte, players: 2, rounds: 40)
        for preset in Options.presets {
            let result = mine.with(rulesOf: preset.options)
            #expect(result.level == .forte && result.players == 2 && result.rounds == 40)
        }
    }
}
