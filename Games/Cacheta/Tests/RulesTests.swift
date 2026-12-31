import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable @_spi(Tuning) import CachetaRules

/// Três jogos prontos e uma mão que não ajuda ninguém.
private let ready = "2c 3c 4c 7d 8d 9d Jh Js Jc"
private let messy = "2h 5s 8h Js 3d 6c 9s Qd Kc"

@Suite struct RulesTests {
    @Test(arguments: everyVariant) func followsTheContract(options: Options) throws {
        for seed in 0..<6 as Range<UInt64> {
            try checkRules(CachetaRules.self, options: options, seed: seed, maxMoves: 500, choose: { state, random in
                // Metade das jogadas é do computador, para alguém bater de vez em quando.
                if random.chance(50, in: 100), let seat = CachetaRules.seatToMove(in: state) {
                    return try? CachetaComputer(level: .casual).chooseMove(
                        from: CachetaRules.observation(of: state, for: seat), seat: seat, random: &random)
                }
                return random.element(of: CachetaRules.legalMoves(in: state))
            }, invariant: { state in
                #expect(state.allCards.count == options.deck.count && Set(state.allCards) == Set(options.deck))
                #expect(!state.vira.isJoker)
                for seat in 0..<state.seatCount where state.phase != .over && state.isAlive(seat) {
                    #expect(state.hands[seat].count == (state.phase == .discard && seat == state.turn ? 10 : 9))
                }
                #expect(CachetaRules.legalMoves(in: state).allSatisfy { CachetaRules.applying($0, to: state) != nil })
                #expect(CachetaRules.legalMoves(in: state).isEmpty == state.isMatchOver)
            })
        }
    }

    @Test func seedIsStableForever() throws {
        let state = try CachetaRules.newGame(options: .standard, seed: 2026)
        #expect(state.hands[0].map(\.description).joined(separator: " ") == stableHand)
        #expect("\(state.vira) \(state.starter)" == stableRest)
    }

    @Test func wildsFollowTheVira() {
        func wilds(_ vira: String, _ wild: Options.Wild) -> [Card] {
            [Card].decks().filter { Options(wild: wild).isWild($0, vira: cards(vira)[0]) }
        }
        #expect(wilds("8c", .sameColor) == cards("9c 9s"))
        #expect(wilds("Kh", .sameColor) == cards("Ad Ah"))
        #expect(wilds("Kh", .anySuit) == cards("Ac Ad Ah As"))
        #expect(wilds("Kh", .none).isEmpty)
        #expect(wilds("Kh", .deuces) == cards("2c 2d 2h 2s"))
        #expect(Options(wild: .none, jokers: true).isWild(.joker(0), vira: cards("Kh")[0]))
    }

    @Test func drawingAndDiscarding() throws {
        let start = try State.table([messy, messy], top: "4d 10s")
        #expect(start.after(.takeDiscard) == nil && start.after(.knock) == nil && start.after(.discard(start.hands[0][0])) == nil)
        let drawn = try #require(start.after(.drawStock))
        #expect(drawn.hands[0].last == cards("4d")[0] && drawn.after(.knock) == nil && drawn.after(.drawStock) == nil)
        let passed = try #require(drawn.after(.discard(cards("Kc")[0])))
        #expect(passed.turn == 1 && passed.pile == cards("Kc"))
        // Não se devolve a carta que acabou de sair do lixo.
        let taken = try #require(passed.after(.takeDiscard))
        #expect(taken.pickups == [[], cards("Kc")] && taken.after(.discard(cards("Kc")[0])) == nil)
        #expect(taken.after(.discard(taken.hands[1][0]))?.turn == 0)
    }

    @Test func knockingCostsOneOrTwo() throws {
        let nine = try #require(try State.table([ready, messy, messy], top: "6s").after(.drawStock, .knock))
        #expect(nine.lives == [10, 9, 9] && nine.result?.win?.spare == cards("6s")[0] && nine.phase == .over)
        let ten = try #require(try State.table([ready, messy, messy], top: "5c").after(.drawStock, .knock))
        #expect(ten.lives == [10, 8, 8] && ten.result?.win?.usesTen == true)
        let flat = Options(tenCardsCostTwo: false)
        #expect(try State.table([ready, messy], top: "5c", options: flat).after(.drawStock, .knock)?.lives == [10, 9])
        #expect(nine.after(.nextHand)?.starter == 1)
    }

    /// Dois lugares batem com a mesma carta: vale a ordem da mesa, a partir de quem descartou.
    @Test func claimingOutOfTurn() throws {
        let waiting = "2c 3c 4c 7d 8d 9d Jh Js 5s"
        let hands = [messy.replacingOccurrences(of: "Js", with: "4s"), messy, waiting, "2s 3s 4s 7h 8h 9h Jd Jh 6d"]
        let start = try State.table(hands, top: "Jc")
        let offered = try #require(start.after(.drawStock, .discard(cards("Jc")[0])))
        #expect(offered.phase == .claim && offered.claimants == [2, 3] && CachetaRules.seatToMove(in: offered) == Seat(2))
        #expect(offered.after(.drawStock) == nil && offered.after(.takeDiscard) == nil)
        let won = try #require(offered.after(.knock))
        #expect(won.result?.winner == 2 && won.lives == [9, 9, 10, 9] && won.pile.isEmpty)
        #expect(offered.after(.pass, .knock)?.result?.winner == 3)
        let declined = try #require(offered.after(.pass, .pass))
        #expect(declined.phase == .draw && declined.turn == 1 && declined.pile == cards("Jc"))
        // Sem a regra, só quem é o próximo pode pegar.
        let strict = try State.table(hands, top: "Jc", options: Options(claimsOutOfTurn: false))
        #expect(strict.after(.drawStock, .discard(cards("Jc")[0]))?.phase == .draw)
    }

    @Test func aDiscardedWildIsPlain() throws {
        // Vira 9 de paus: o 10 de espadas é curinga até passar pelo lixo.
        let waiting = "2c 3c 4c 7d 8d 9d Jh Js 5s"
        let hands = [messy.replacingOccurrences(of: "Js", with: "4s"), waiting]
        let ten = cards("10s")[0]
        let plain = try #require(try State.table(hands, vira: "9c", top: "10s").after(.drawStock, .discard(ten)))
        #expect(plain.phase == .draw && !plain.isWild(ten) && plain.after(.takeDiscard, .knock) == nil)
        let loose = Options(discardedWildIsPlain: false)
        let kept = try #require(try State.table(hands, vira: "9c", top: "10s", options: loose).after(.drawStock, .discard(ten)))
        #expect(kept.claimants == [1] && kept.after(.knock)?.result?.winner == 1)
    }

    @Test func trinesMayRepeatSuits() throws {
        let hands = ["2c 3c 4c 7d 8d 9d Jh Js 5s", messy]
        let start = try State.table(hands, top: "Js")
        #expect(start.after(.drawStock, .knock) == nil)
        let loose = try State.table(hands, top: "Js", options: Options(repeatsSuits: true))
        #expect(loose.after(.drawStock, .knock)?.result?.winner == 0)
    }

    @Test func aPrintedJokerIsAlwaysWild() throws {
        var start = try State.table([messy, "2c 3c 4c 7d 8d 9d Jh Js 5s"], options: Options(wild: .none, jokers: true))
        start.stock = start.stock.filter { !$0.isJoker } + [.joker(1, deck: 1), .joker(0, deck: 1), .joker(1), .joker(0)]
        let offered = try #require(start.after(.drawStock, .discard(.joker(0))))
        #expect(offered.claimants == [1] && offered.plain.isEmpty)
        #expect(offered.after(.knock)?.result?.win?.melds.contains { $0.contains(.joker(0)) } == true)
    }

    @Test func runningCostsOneAndStayingCostsTwo() throws {
        var start = try CachetaRules.newGame(options: Options(players: 3, allowsRunning: true), seed: 1)
        #expect(start.phase == .decide && start.after(.drawStock) == nil)
        let first = start.turn, second = (first + 1) % 3, third = (first + 2) % 3
        #expect(CachetaRules.seatToMove(in: start) == Seat(first))
        // Todos ficam: quem abre a rodada é quem abriria sem a regra.
        let all = try #require(start.after(.stay, .stay, .stay))
        #expect(all.phase == .draw && all.turn == first && all.lives == [10, 10, 10])
        // Correu o primeiro: abre o seguinte, e a vez passa por cima dele.
        var two = try #require(start.after(.run, .stay, .stay))
        #expect(two.phase == .draw && two.turn == second && two.lives[first] == 9)
        two = try #require(two.after(.drawStock, .discard(two.hands[second][0])))
        #expect(two.turn == third || two.phase == .claim)
        // Sobrou um: a rodada acaba sem ninguém mais perder.
        let alone = try #require(start.after(.run, .run))
        #expect(alone.phase == .over && alone.result == .init(winner: third, win: nil, cost: 0))
        #expect(alone.lives[third] == 10 && alone.after(.nextHand)?.starter == second)
        // Quem tem um ponto não corre.
        start.lives = [1, 1, 1]
        start.deal()
        #expect(start.phase == .draw)
    }

    @Test func knockingAfterRunning() throws {
        var state = try State.table([ready, messy, messy], top: "6s", options: Options(allowsRunning: true))
        (state.phase, state.deciders, state.ran, state.lives) = (.draw, [], [false, true, false], [10, 9, 10])
        #expect(state.after(.drawStock, .knock)?.lives == [10, 9, 8])
        var ten = try State.table([ready, messy, messy], top: "5c", options: Options(allowsRunning: true))
        (ten.phase, ten.deciders) = (.draw, [])
        #expect(ten.after(.drawStock, .knock)?.lives == [10, 7, 7])
    }

    @Test func theEmptyStockEndsTheHandWithoutLosers() throws {
        var state = try State.table([messy, messy], top: "4d")
        state.stock = cards("4d")
        let end = try #require(state.after(.drawStock, .discard(cards("4d")[0])))
        #expect(end.phase == .over && end.result == .init(winner: nil, win: nil, cost: 0) && end.lives == [10, 10])
        #expect(end.after(.nextHand)?.hands.allSatisfy { $0.count == 9 } == true)
    }

    @Test func eliminationAndTheEndOfTheMatch() throws {
        let hands = [ready, messy, messy]
        let out = try #require(try State.table(hands, top: "6s", lives: [3, 1, 4]).after(.drawStock, .knock))
        #expect(out.lives == [3, 0, 3] && !out.isMatchOver)
        let next = try #require(out.after(.nextHand))
        #expect(next.starter == 2 && next.hands[1].isEmpty)
        #expect(next.after(.drawStock, .discard(next.hands[2][0]))?.phase == .claim
            || next.after(.drawStock, .discard(next.hands[2][0]))?.turn == 0)
        let won = try #require(try State.table(hands, top: "5c", lives: [3, 1, 2]).after(.drawStock, .knock))
        #expect(won.isMatchOver && CachetaRules.status(of: won) == .finished(.won(by: [Seat(0)])))
        // O jogador saiu: acaba ali, com quem tem mais pontos na frente.
        var lost = try State.table([messy, ready, messy], top: "6s", lives: [1, 5, 9])
        lost.turn = 1
        lost = try #require(lost.after(.drawStock, .knock))
        #expect(lost.lives == [0, 5, 8] && CachetaRules.status(of: lost) == .finished(.won(by: [Seat(2)])))
        #expect(CachetaRules.seatToMove(in: lost) == nil && lost.after(.nextHand) == nil)
    }
}

private let stableHand = "6♥'1 A♠'1 5♥'1 A♥'1 10♠'1 4♥'1 Q♠'1 10♦ J♠'1"
private let stableRest = "4♥ 2"
