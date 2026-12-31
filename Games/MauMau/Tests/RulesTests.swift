import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable @_spi(Tuning) import MauMauRules

@Suite struct RulesTests {
    @Test(arguments: everyVariant) func followsTheContract(options: Options) throws {
        for seed in 0..<6 as Range<UInt64> {
            try checkRules(MauMauRules.self, options: options, seed: seed, maxMoves: 600, choose: { state, random in
                random.element(of: MauMauRules.legalMoves(in: state))
            }, invariant: { state in
                let all = state.allCards
                #expect(all.count == options.deck.count && Set(all) == Set(options.deck))
                let moves = MauMauRules.legalMoves(in: state)
                #expect(moves.allSatisfy { MauMauRules.applying($0, to: state) != nil })
                // Nunca trava: sempre há o que fazer até a partida acabar.
                #expect(moves.isEmpty == state.isMatchOver)
                #expect((0..<state.seatCount).allSatisfy { state.isAlive($0) || state.phase == .over || state.hands[$0].isEmpty })
                #expect(state.phase == .over || state.isAlive(state.turn))
                #expect(state.phase == .over || state.hands.indices.allSatisfy { !state.isAlive($0) || !state.hands[$0].isEmpty })
            })
        }
    }

    @Test func seedIsStableForever() throws {
        let state = try MauMauRules.newGame(options: .standard, seed: 2026)
        #expect(state.hands[0].map(\.description).joined(separator: " ") == "4♥ 6♥'1 A♠'1 5♥'1 A♥'1 10♠'1 4♥'1")
        #expect("\(state.top) \(state.starter)" == "6♦ 2")
    }

    @Test func followsSuitOrRank() throws {
        let state = try State.table(["3c 5h 8d Jd", "2c 2d"], pile: "5c")
        #expect(Set(MauMauRules.playable(in: state)) == Set(cards("3c 5h Jd")))
        #expect(state.after(.play(card("8d"))) == nil && state.after(.pass) == nil)
        // O naipe é obrigatório com o valete e proibido com as outras.
        #expect(state.after(.play(card("Jd"))) == nil && state.after(.play(card("3c"), suit: .hearts)) == nil)
        let next = try #require(state.after(.play(card("Jd"), suit: .hearts)))
        #expect(next.suit == .hearts && next.turn == 1)
        // Com outro naipe escolhido, a carta de cima ainda vale pelo valor.
        #expect(try #require(state.after(.play(card("5h")))).suit == .hearts)
    }

    @Test func theFirstCardHasNoEffect() throws {
        for seed in 0..<200 as Range<UInt64> {
            let state = try MauMauRules.newGame(options: Options(jokers: true), seed: seed)
            #expect(!state.options.isSpecial(state.top))
        }
    }

    @Test func acesSkipAndQueensReverse() throws {
        let state = try State.table(["Ac Qc 3h 3d", "2c 2d", "2h 2s", "4c 4d"], pile: "5c")
        let skipped = try #require(state.after(.play(card("Ac"))))
        #expect(skipped.turn == 2 && skipped.events.contains(.skipped(seat: 1)))
        let reversed = try #require(state.after(.play(card("Qc"))))
        #expect(reversed.turn == 3 && reversed.direction == -1)
        // Entre dois, as duas devolvem a vez.
        let pair = try State.table(["Ac Qc 3h 3d", "2c 2d"], pile: "5c")
        #expect(pair.after(.play(card("Ac")))?.turn == 0 && pair.after(.play(card("Qc")))?.turn == 0)
        #expect(pair.after(.play(card("Ac")), .play(card("Qc")))?.turn == 0)
    }

    @Test func theAceMayPlayAgain() throws {
        let options = Options(ace: .again)
        let state = try State.table(["Ac 8c 3h Ad", "2c 2d", "2h 2s"], pile: "5c", next: "Kh", options: options)
        let again = try #require(state.after(.play(card("Ac"))))
        #expect(again.turn == 0 && !again.events.contains(.skipped(seat: 1)))
        #expect(Set(MauMauRules.playable(in: again)) == Set(cards("8c Ad")))
        #expect(again.after(.play(card("8c")))?.turn == 1)
        // Sem outra que sirva, compra e, se nem essa servir, passa a vez.
        let stuck = try State.table(["Ac 3h 4d", "2c 2d"], pile: "5c", next: "Kh", options: options)
        #expect(stuck.after(.play(card("Ac")), .draw)?.turn == 1)
        // Não se bate com ele.
        let last = try State.table(["Ac", "2c 2d"], pile: "5c", options: options)
        #expect(MauMauRules.playable(in: last).isEmpty && last.after(.draw) != nil)
        let plain = try State.table(["Ac 3h 4d", "2c 2d", "2h"], pile: "5c", options: Options(ace: .plain))
        #expect(plain.after(.play(card("Ac")))?.turn == 1)
    }

    @Test func eachCardMayLoseOrGainItsEffect() throws {
        let hands = ["8c Qc 3h 3d", "2c 2d", "2h 2s"]
        let eight = try State.table(hands, pile: "5c", options: Options(eightSkips: true, queenReverses: false))
        #expect(eight.after(.play(card("8c")))?.turn == 2)
        #expect(eight.after(.play(card("Qc")))?.direction == 1 && eight.after(.play(card("Qc")))?.turn == 1)
        #expect(try State.table(hands, pile: "5c").after(.play(card("8c")))?.turn == 1)
    }

    /// Nem quando o naipe pedido é o do segundo valete.
    @Test func aJackMayNotLandOnAJack() throws {
        let hands = ["Jd 3h 3d", "Js 2s 4d"]
        let strict = try State.table(hands, pile: "5c", options: Options(jackOnJack: false))
        #expect(MauMauRules.playable(in: try #require(strict.after(.play(card("Jd"), suit: .spades)))) == cards("2s"))
        let free = try State.table(hands, pile: "5c")
        #expect(MauMauRules.playable(in: try #require(free.after(.play(card("Jd"), suit: .spades)))) == cards("Js 2s"))
    }

    @Test func theShortDeckStartsAtSeven() {
        let deck = Options(jokers: true, deckKind: .short).deck
        // Sem curingas, mesmo pedidos.
        #expect(deck.count == 64 && deck.allSatisfy { !$0.isJoker && ($0.rank == .ace || $0.rank!.rawValue >= 7) })
    }

    @Test func theTurnSkipsWhoIsOut() throws {
        let state = try State.table(["Ac Qc 3h 3d", "", "2h 2s", "4c 4d"], pile: "5c", points: [50, 0, 50, 50])
        #expect(state.after(.play(card("3c"))) == nil)
        #expect(state.after(.play(card("Ac")))?.turn == 3)
        #expect(state.after(.draw, .pass)?.turn ?? state.after(.draw)?.turn == 2)
    }

    @Test func sevensStack() throws {
        let hands = ["7c 3h 3d", "7d 2c 2d", "8h 8s 4c", "4d 4h"]
        let state = try State.table(hands, pile: "5c", next: "Kc Kd Kh Ks")
        let hit = try #require(state.after(.play(card("7c"))))
        #expect(hit.pending == 2 && MauMauRules.playable(in: hit) == cards("7d"))
        let passed = try #require(hit.after(.play(card("7d"))))
        #expect(passed.pending == 4 && passed.turn == 2 && MauMauRules.playable(in: passed).isEmpty)
        let paid = try #require(passed.after(.draw))
        #expect(paid.hands[2].count == 7 && paid.pending == 0 && paid.turn == 3)
        #expect(paid.events == [.drew(seat: 2, count: 4)])

        let flat = try State.table(hands, pile: "5c", options: Options(stacks: false))
        #expect(MauMauRules.playable(in: try #require(flat.after(.play(card("7c"))))).isEmpty)
    }

    /// Um valete não livra ninguém da conta.
    @Test func jacksDoNotAnswerSevens() throws {
        let state = try State.table(["7c 3h 3d", "Jd 2c", "4d 4h"], pile: "5c")
        let hit = try #require(state.after(.play(card("7c"))))
        #expect(MauMauRules.playable(in: hit).isEmpty && hit.after(.pass) == nil && hit.after(.draw)?.turn == 2)
    }

    @Test func jokersCostFive() throws {
        let state = try State.table(["* 3h 3d", "7d 2c", "4d 4h"], pile: "5c", options: Options(jokers: true))
        let hit = try #require(state.after(.play(.joker(0), suit: .spades)))
        #expect(hit.pending == 5 && hit.suit == .spades && MauMauRules.playable(in: hit) == cards("7d"))
        #expect(hit.after(.draw)?.hands[1].count == 7)
        #expect(hit.after(.play(card("7d"), announces: true))?.pending == 7)
    }

    @Test func ninesHitThePreviousPlayer() throws {
        let hands = ["9c 3h 3d", "2c 2d", "4d 4h"]
        let state = try #require(try State.table(hands, pile: "5c").after(.play(card("9c"))))
        #expect(state.hands.map(\.count) == [2, 2, 3] && state.turn == 1)
        let plain = try #require(try State.table(hands, pile: "5c", options: Options(nines: false)).after(.play(card("9c"))))
        #expect(plain.hands.map(\.count) == [2, 2, 2])
    }

    @Test func drawingOne() throws {
        let useless = try State.table(["3h 3d", "2c 2d"], pile: "5c", next: "8h")
        let ended = try #require(useless.after(.draw))
        #expect(ended.turn == 1 && ended.hands[0].last == card("8h") && ended.lacks[0] == .init(suit: .clubs, rank: .five))

        // A carta que serve pode sair ou ficar, mas só ela.
        let useful = try #require(try State.table(["4c 3d", "2c 2d"], pile: "5c", next: "8c").after(.draw))
        #expect(useful.turn == 0 && MauMauRules.playable(in: useful) == cards("8c") && useful.after(.draw) == nil)
        #expect(useful.after(.pass)?.turn == 1 && useful.after(.play(card("8c"), announces: false))?.turn == 1)
    }

    @Test func drawingUntilPlayable() throws {
        let options = Options(draw: .untilPlayable)
        let state = try State.table(["3h 3d", "2c 2d"], pile: "5c", next: "8h 8d 8c", options: options)
        let second = try #require(state.after(.draw, .draw))
        #expect(second.turn == 0 && second.after(.pass) == nil)
        let third = try #require(second.after(.draw))
        #expect(MauMauRules.playable(in: third) == cards("8c") && third.after(.draw) == nil && third.after(.pass) == nil)
    }

    @Test func forgettingCostsTwo() throws {
        let state = try State.table(["3c 8d", "2c 2d"], pile: "5c")
        #expect(state.after(.play(card("3c"), announces: true))?.hands[0].count == 1)
        let forgot = try #require(state.after(.play(card("3c"))))
        #expect(forgot.hands[0].count == 3 && forgot.events.last == .forgot(seat: 0, count: 2))
        #expect(MauMauRules.reveals(.play(card("3c")), from: state, to: forgot))
        // Avisar à toa não vale.
        let early = try State.table(["3c 8d 9d", "2c 2d"], pile: "5c")
        #expect(early.after(.play(card("3c"), announces: true)) == nil)
        let quiet = try State.table(["3c 8d", "2c 2d"], pile: "5c", options: Options(announces: false))
        #expect(quiet.after(.play(card("3c")))?.hands[0].count == 1)
        #expect(quiet.after(.play(card("3c"), announces: true)) == nil)
    }

    @Test func winningARound() throws {
        let state = try State.table(["3c", "Ac Kd 4h", "7s Jh"], pile: "5c")
        let over = try #require(state.after(.play(card("3c"))))
        #expect(over.phase == .over && over.result == .init(winner: 0, costs: [0, 29, 17]) && over.points == [100, 71, 83])
        let next = try #require(over.after(.nextRound))
        #expect(next.starter == 1 && next.turn == 1 && next.roundNumber == 2)
    }

    /// Quem bate com um sete ainda faz o próximo comprar, antes da conta.
    @Test func theLastCardStillBites() throws {
        let state = try State.table(["7c", "2d", "2h"], pile: "5c", next: "Kc Kd")
        let over = try #require(state.after(.play(card("7c"))))
        #expect(over.result?.costs == [0, 22, 2] && over.pending == 0)
        let jack = try State.table(["Jd", "2d"], pile: "5c")
        #expect(jack.after(.play(card("Jd")))?.phase == .over)

        let strict = try State.table(["7c", "2d"], pile: "5c", options: Options(endsOnSpecial: false))
        #expect(MauMauRules.playable(in: strict).isEmpty && strict.after(.draw) != nil)
    }

    @Test func theMatchEnds() throws {
        func over(_ points: [Int], length: Options.Length = .hundred) throws -> State {
            var options = Options(length: length)
            options.players = 3
            return try #require(try State.table(["3c", "Ac Kd 4h", "7s Jh"], pile: "5c", options: options, points: points)
                .after(.play(card("3c"))))
        }
        #expect(try over([40, 30, 20]).isMatchOver == false)
        let last = try over([1, 29, 17])
        #expect(last.points == [1, 0, 0] && MauMauRules.status(of: last) == .finished(.won(by: [Seat(0)])))
        let one = try over([1, 1, 1], length: .oneRound)
        #expect(one.points == [1, 1, 1] && MauMauRules.status(of: one) == .finished(.won(by: [Seat(0)])))
        // Quem sai não fica assistindo; em sala, a partida segue enquanto houver uma pessoa.
        var out = try over([40, 30, 40])
        out.points = [0, 30, 20]
        #expect(MauMauRules.status(of: out) == .finished(.won(by: [Seat(1)])))
        #expect(try #require(MauMauRules.seating([0, 2], in: out)).isMatchOver == false)
    }

    /// O monte vazio se refaz com as cartas jogadas, menos a de cima; sem nada para comprar, passa-se a vez.
    @Test func theStockRunsOut() throws {
        var state = try State.table(["3h 3d", "2c 2d"], pile: "4s 4h 5c")
        let rest = state.stock
        state.stock = []
        state.hands[1] += rest
        let refilled = try #require(state.after(.draw))
        #expect(refilled.pile == cards("5c") && refilled.stock.count == 1 && refilled.hands[0].count == 3)

        var bare = state
        bare.pile = cards("5c")
        bare.hands[1] += cards("4s 4h")
        #expect(bare.after(.draw) == nil && bare.after(.pass)?.turn == 1)
        bare.pending = 4
        let paid = try #require(bare.after(.draw))
        #expect(paid.turn == 1 && paid.pending == 0 && paid.hands[0].count == 2)
    }

    @Test func undoStopsAtNews() throws {
        let state = try State.table(["3c 8d 9d", "2c 2d 4d"], pile: "5c", next: "8h")
        let played = try #require(state.after(.play(card("3c"))))
        #expect(!MauMauRules.reveals(.play(card("3c")), from: state, to: played))
        #expect(MauMauRules.reveals(.draw, from: state, to: try #require(state.after(.draw))))
        #expect(MauMauRules.reveals(.play(card("2c")), from: played, to: try #require(played.after(.play(card("2c"))))))
    }

    @Test func presetsKeepWhatIsNotARule() {
        let mine = Options(level: .forte, players: 3, length: .fifty)
        for preset in Options.presets {
            let result = mine.with(rulesOf: preset.options)
            #expect(result.level == .forte && result.players == 3 && result.length == .fifty)
        }
        #expect(mine.with(rulesOf: Options.presets[1].options).jokers)
    }
}
