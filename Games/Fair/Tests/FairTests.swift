import CardCore
import FairRules
import SuiteCore
import SuiteTestSupport
import Testing

private typealias Rules = FairRules

private let names: [Character: Suit] = ["p": .clubs, "o": .diamonds, "c": .hearts, "e": .spades]

/// "Kc" é o rei de copas; "10e", o dez de espadas; um apóstrofo pede a cópia do segundo baralho.
private func card(_ text: String) -> Card {
    var text = text
    let deck = text.last == "'" ? 1 : 0
    if deck == 1 { text.removeLast() }
    let suit = names[text.removeLast()]!
    let rank = Rank.allCases.first { $0.symbol == text }!
    return Card(rank, suit, deck: deck)
}

private func cards(_ text: String) -> [Card] { text.split(separator: " ").map { card(String($0)) } }

/// Uma rodada com a mão dada, as prendas dadas e tudo o mais neutro.
private func table(
    _ hand: String, _ trinkets: [Trinket] = [], enhance: [String: Enhancement] = [:]
) throws -> FairState {
    var state = try Rules.newGame(options: FairOptions(), seed: 1)
    state.hand = cards(hand)
    for card in state.hand where !state.deck.contains(where: { $0.card == card }) {
        state.deck.append(FairCard(card))
    }
    for (name, enhancement) in enhance {
        let index = state.deck.firstIndex { $0.card == card(name) }!
        state.deck[index].enhancement = enhancement
    }
    state.trinkets = trinkets.map { OwnedTrinket($0) }
    state.money = 0
    state.auctioneer = .noDiscards
    return state
}

private func total(_ played: String, _ hand: String? = nil, _ trinkets: [Trinket] = [],
                   enhance: [String: Enhancement] = [:]) throws -> Int {
    let state = try table(hand ?? played, trinkets, enhance: enhance)
    return FairScoring.score(cards(played), in: state).total
}

private func kind(_ played: String, _ trinkets: [Trinket] = [], enhance: [String: Enhancement] = [:]) throws -> HandKind {
    FairScoring.classify(cards(played), in: try table(played, trinkets, enhance: enhance)).kind
}

/// Joga como quem não pensa: uma ação legal qualquer.
private func anyMove(_ state: FairState, _ random: inout SeededGenerator) -> FairMove? {
    var moves: [FairMove] = []
    if let pending = state.pending {
        switch pending {
        case .pack(let offered): moves = offered.map { .pick($0.card) }
        case .removal, .enhance: moves = [.pick(random.element(of: state.deck)!.card)]
        }
        moves.append(.skip)
    } else if state.isShopping {
        moves = state.offers.indices.map { .buy($0) } + [.reroll, .leaveShop, .leaveShop]
        moves += state.trinkets.indices.map { .sell($0) }
        if state.trinkets.count > 1 { moves.append(.shift(0, by: 1)) }
    } else {
        let count = 1 + random.int(below: min(5, state.hand.count))
        let chosen = Array(random.shuffled(state.hand).prefix(count))
        moves = [.play(chosen), .play(chosen), .discard(chosen), .play(Array(state.hand.prefix(5)))]
    }
    return random.element(of: moves.filter { Rules.applying($0, to: state) != nil })
        ?? (state.isShopping ? .leaveShop : .play(Array(state.hand.prefix(5))))
}

@Suite struct FairTests {
    @Test func everyKindOfHandIsRecognised() throws {
        let expected: [(String, HandKind)] = [
            ("Kc 2p", .highCard), ("Kc Ke 3p", .pair), ("Kc Ke 3p 3o", .twoPair), ("7c 7e 7p", .trips),
            ("Ac 2e 3p 4o 5c", .straight), ("10c Je Qp Ko Ac", .straight), ("2c 5c 9c Jc Kc", .flush),
            ("7c 7e 7p 2o 2c", .fullHouse), ("7c 7e 7p 7o 2c", .quads), ("5c 6c 7c 8c 9c", .straightFlush),
            ("7c 7e 7p 7o 7c'", .quints), ("7c 7c' 7c 2c 2c'", .flushHouse),
        ]
        for (played, wanted) in expected where Set(cards(played)).count == cards(played).count {
            #expect(try kind(played) == wanted, "\(played)")
        }
        // Não dá a volta: Q K A 2 3 não é sequência.
        #expect(try kind("Qc Ke Ap 2o 3c") == .highCard)
    }

    @Test func ruleTrinketsChangeWhatCounts() throws {
        #expect(try kind("5c 6e 7p 8o") == .highCard)
        #expect(try kind("5c 6e 7p 8o", [.shortcut]) == .straight)
        #expect(try kind("2c 5c 9c Jc", [.shortcut]) == .flush)
        #expect(try kind("2c 4e 6p 8o 10c", [.bonfireJump]) == .straight)
        #expect(try kind("2c 5c 9o Jo Kc") == .highCard)
        #expect(try kind("2c 5c 9o Jo Kc", [.dusk]) == .flush)
        #expect(try kind("Kc Qe 3p", [.kinfolk]) == .pair)
        #expect(try kind("2c 5c 9c Jc Ke", enhance: ["Ke": .rainbow]) == .flush)
        let state = try table("Kc Ke 3p", [.cord])
        #expect(FairScoring.classify(cards("Kc Ke 3p"), in: state).scoring.count == 3)
    }

    @Test func theSumIsExact() throws {
        // Par nível 1: (15 + 10 + 10) × 2.
        #expect(try total("Kc Ke 3p") == 70)
        // Carta alta, o ás: (10 + 11) × 1.
        #expect(try total("Ac 9e") == 21)
        var state = try table("Kc Ke")
        state.levels[HandKind.pair.rawValue] = 3
        #expect(FairScoring.score(cards("Kc Ke"), in: state).total == (45 + 20) * 4)
    }

    @Test func plusAndTimesDependOnTheOrderOfTheSlots() throws {
        // Dois pares de reis e damas: 65 pontos e mult 2. O ×3 antes do +8 dá 14; depois dele, 30.
        #expect(try total("Kc Ke Qc Qe", nil, [.wedding, .pastryStall]) == 65 * (2 * 3 + 8))
        #expect(try total("Kc Ke Qc Qe", nil, [.pastryStall, .wedding]) == 65 * ((2 + 8) * 3))
        // Os enfeites da carta entram na vez dela: +4 e depois ×1,5 na segunda.
        let state = try table("Kc Ke", enhance: ["Kc": .glitter, "Ke": .mirror])
        let tally = FairScoring.score(cards("Kc Ke"), in: state)
        #expect(tally.mult == 9 && tally.points == 35 && tally.total == 315)
        #expect(tally.steps.map(\.effect) == [.points(10), .mult(4), .points(10), .times(1.5)])
    }

    @Test func halvesStayExactAndRoundDownOnce() throws {
        // Três rainhas com Rainha do milho: mult 3 × 1,5³ = 10,125, e 65 pontos.
        let state = try table("Qc Qe Qp", [.cornQueen])
        let tally = FairScoring.score(cards("Qc Qe Qp"), in: state)
        #expect(tally.mult == 10.125 && tally.points == 65 && tally.total == 658)
    }

    @Test func countingAgainRepeatsEverythingOnTheCard() throws {
        // A primeira conta três vezes com o Abre-alas, cada uma com a fita.
        let state = try table("7c 7e", [.opener, .luckySeven], enhance: ["7c": .ribbon])
        let tally = FairScoring.score(cards("7c 7e"), in: state)
        #expect(tally.points == 15 + 3 * (7 + 30) + 7 && tally.mult == 2 + 4 * 7)
        // Carimbo e Bis somam: três vezes.
        let stamped = try table("Kc", [.encore], enhance: ["Kc": .stamp])
        #expect(FairScoring.score(cards("Kc"), in: stamped).points == 10 + 3 * 10)
    }

    @Test func heldCardsCountAfterThePlayedOnes() throws {
        #expect(try total("2c 2e", "2c 2e Kp Ko", [.bestMan]) == Int(19.0 * 2 * 1.5 * 1.5))
        #expect(try total("2c 2e", "2c 2e Kp Ko", [.bestMan], enhance: ["Kp": .stamp]) == Int(19.0 * 2 * 3.375))
        // Prato guardado: o dobro da menor carta que ficou.
        #expect(try total("Kc Ke", "Kc Ke 5p Ap", [.savedPlate]) == 35 * (2 + 10))
    }

    @Test func copiesFollowTheSlots() throws {
        let plain = 70
        #expect(try total("Kc Ke", nil, [.parrot, .cottonCandy]) == (35 + 120) * 2)
        #expect(try total("Kc Ke", nil, [.cottonCandy, .mirrorStall]) == (35 + 120) * 2)
        // Sem ninguém à direita, ou imitando a si mesma, não vale nada.
        #expect(try total("Kc Ke", nil, [.parrot]) == plain)
        #expect(try total("Kc Ke", nil, [.mirrorStall, .parrot]) == plain)
        #expect(try total("Kc Ke", nil, [.parrot, .mirrorStall]) == plain)
        // Imitar um imitador segue até a prenda de verdade.
        #expect(try total("Kc Ke", nil, [.pastryStall, .parrot, .mirrorStall]) == 35 * (2 + 8 + 8 + 8))
    }

    @Test func theAuctioneerSilencesCards() throws {
        var state = try table("Kc Ko")
        state.stage = .auction
        state.auctioneer = .drizzle
        let tally = FairScoring.score(cards("Kc Ko"), in: state)
        #expect(tally.kind == .pair && tally.total == (15 + 10) * 2)
        state.auctioneer = .halfBase
        #expect(FairScoring.score(cards("Kc Ko"), in: state).total == (7 + 20) * 1)
        state.auctioneer = .fiveOnly
        state.hand = cards("Kc Ko 2p 3p 4p 9e")
        #expect(!Rules.canPlay(cards("Kc Ko"), in: state))
        state.auctioneer = .noRepeat
        state.kindsThisRound = [.pair]
        #expect(!Rules.canPlay(cards("Kc Ko"), in: state) && Rules.canPlay(cards("Kc"), in: state))
    }

    @Test func growingTrinketsCountTheHandThatGrowsThem() throws {
        var state = try table("Kc Ke 3p 4p 5p 9o 9e 2c", [.bonfire, .bingo])
        state.target = 1_000_000
        state = try #require(Rules.applying(.play(cards("Kc Ke")), to: state))
        #expect(state.lastTally?.total == 35 * (2 + 2))
        #expect(state.trinkets.map(\.counter) == [1, 0])
        state.hand = cards("9o 9e 3p 4p 5p")
        state = try #require(Rules.applying(.play(cards("9o 9e 3p 4p 5p")), to: state))
        #expect(state.trinkets.map(\.counter) == [2, 1])
        #expect(state.lastTally?.total == (15 + 18 + 20) * (2 + 4))
    }

    @Test func noTrinketIsUseless() throws {
        // Cada prenda precisa mudar alguma conta, regra ou prêmio em alguma de muitas situações sorteadas.
        var idle = Set(Trinket.allCases)
        let everyCard = [Card].decks(1)
        for seed in UInt64(1)...6_000 where !idle.isEmpty {
            var random = SeededGenerator(seed: seed)
            var drawn = Array(random.shuffled(everyCard).prefix(8))
            // Metade das vezes, a mão é do mesmo naipe ou de cartas próximas, para aparecerem jogos fortes.
            if seed % 2 == 0 { drawn = Array(random.shuffled(everyCard.filter { $0.suit == drawn[0].suit }).prefix(8)) }
            if seed % 3 == 0 {
                drawn = Array(random.shuffled(everyCard.filter { $0.rank!.rawValue <= 5 || $0.rank! >= .jack }).prefix(8))
            }
            var state = try table("2c")
            state.hand = drawn
            state.pile = Array(everyCard.filter { !drawn.contains($0) }.prefix(20))
            state.money = random.int(below: 30)
            state.handsLeft = 1 + random.int(below: 4)
            state.discardsLeft = random.int(below: 3)
            state.streak = 1 + random.int(below: 3)
            state.deck.removeLast(random.int(below: 3))
            state.deck = (state.deck + drawn.filter { card in !state.deck.contains { $0.card == card } }.map { FairCard($0) })
            if seed % 5 == 0 { state.deck[0].enhancement = .coin }
            let played = Array(drawn.prefix(1 + random.int(below: 5)))
            for trinket in idle {
                var with = state, without = state
                let counter = trinket == .parrot || trinket == .mirrorStall ? 0 : 2
                with.trinkets = [OwnedTrinket(trinket, counter: counter)]
                if trinket == .parrot { with.trinkets.append(OwnedTrinket(.pastryStall)) }
                if trinket == .mirrorStall { with.trinkets.insert(OwnedTrinket(.pastryStall), at: 0) }
                without.trinkets = with.trinkets.filter { $0.kind != trinket }
                let a = FairScoring.score(played, in: with), b = FairScoring.score(played, in: without)
                if a.total != b.total || a.money != b.money || a.kind != b.kind || a.scoring != b.scoring
                    || with.handSize != without.handSize || with.handsPerRound != without.handsPerRound
                    || with.discardsPerRound != without.discardsPerRound {
                    idle.remove(trinket)
                }
            }
        }
        // Estas só aparecem no prêmio da rodada e na barraca, conferidos nos testes abaixo.
        #expect(idle.subtracting([.yeast, .raffle, .bonfire, .bingo, .fireworks, .savingsBook, .tip,
                                  .houseprize, .haggle]).isEmpty, "\(idle)")
    }

    @Test func theRewardIsExact() throws {
        var state = try table("Ac Ae 3p 4p", [.savingsBook, .tip, .houseprize], enhance: ["3p": .coin])
        state.money = 37
        state.target = 10
        state.handsLeft = 4
        state.discardsLeft = 2
        state = try #require(Rules.applying(.play(cards("Ac Ae")), to: state))
        #expect(state.isShopping)
        #expect(state.lastReward == Reward(stage: 3, hands: 3, interest: 7, extra: 3 + 2 + 4))
        #expect(state.money == 37 + 22)
    }

    @Test func theShopSellsAndTheNextRoundDeals() throws {
        var state = try table("Ac Ae", [.haggle])
        state.target = 1
        state = try #require(Rules.applying(.play(cards("Ac Ae")), to: state))
        state.money = 100
        #expect(state.offers.count == 4)
        let price = state.offers[0].price
        guard case .trinket(let trinket) = state.offers[0].item else { return #expect(Bool(false)) }
        #expect(price == trinket.price - 1)
        state = try #require(Rules.applying(.buy(0), to: state))
        #expect(state.money == 100 - price && state.trinkets.last?.kind == trinket)
        #expect(Rules.applying(.buy(0), to: state) == nil)
        state = try #require(Rules.applying(.sell(1), to: state))
        #expect(state.money == 100 - price + trinket.sellPrice)
        state = try #require(Rules.applying(.reroll, to: state))
        #expect(state.rerollPrice == 5 && !state.offers[0].isSold)
        state = try #require(Rules.applying(.leaveShop, to: state))
        #expect(state.stage == .punch && state.hand.count == 8 && state.score == 0 && !state.isShopping)
        #expect(state.target == Rules.target(night: 1, stage: .punch, difficulty: .normal, rule: nil))
    }

    @Test func editingTheDeck() throws {
        var state = try table("Ac Ae")
        state.isShopping = true
        state.money = 20
        state.offers = [Offer(item: .removal, price: 3), Offer(item: .enhance(.mirror), price: 4)]
        state = try #require(Rules.applying(.buy(0), to: state))
        #expect(Rules.applying(.leaveShop, to: state) == nil)
        let count = state.deck.count
        state = try #require(Rules.applying(.pick(card("2p")), to: state))
        #expect(state.deck.count == count - 1 && state.pending == nil)
        state = try #require(Rules.applying(.buy(1), to: state))
        state = try #require(Rules.applying(.pick(card("Ac")), to: state))
        #expect(state.card(card("Ac"))?.enhancement == .mirror && state.money == 13)
    }

    @Test func theLastHandShortOfTheTargetLoses() throws {
        var state = try table("2c 3e")
        state.target = 1_000
        state.handsLeft = 1
        state = try #require(Rules.applying(.play(cards("2c")), to: state))
        #expect(Rules.status(of: state) == .finished(.lost))
    }

    @Test func randomGamesEndAndSurviveSaving() throws {
        for seed in UInt64(1)...60 {
            let options = FairOptions(
                difficulty: .easy, deck: FairOptions.Deck.allCases[Int(seed) % 4])
            let match = try checkRules(
                Rules.self, options: options, seed: seed, maxMoves: 600, choose: anyMove,
                invariant: { state in
                    #expect(state.money >= 0 && state.trinkets.count <= FairState.trinketSlots)
                    #expect(Set(state.deck.map(\.card)).count == state.deck.count)
                    #expect(state.hand.count <= 10 && Set(state.hand).count == state.hand.count)
                })
            #expect(match.status.isFinished, "semente \(seed)")
        }
    }

    @Test func seedIsStableForever() throws {
        let state = try Rules.newGame(options: FairOptions(), seed: 7)
        #expect(state.hand.map(\.description) == ["6♠", "J♣", "J♥", "K♣", "3♥", "Q♦", "4♥", "A♣"])
        #expect(state.auctioneer == .hurry)
    }
}
