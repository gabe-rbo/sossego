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
    state.stage = .popcorn
    return state
}

/// Os pontos da fila, na ordem escrita. `held` são as cartas que ficam na mão.
private func total(_ line: String, _ trinkets: [Trinket] = [], held: String = "",
                   enhance: [String: Enhancement] = [:], change: (inout FairState) -> Void = { _ in }) throws -> Int {
    var state = try table(held.isEmpty ? line : "\(line) \(held)", trinkets, enhance: enhance)
    change(&state)
    return FairScoring.score(cards(line), in: state).total
}

private func money(_ line: String, _ trinkets: [Trinket] = [], enhance: [String: Enhancement] = [:]) throws -> Int {
    FairScoring.score(cards(line), in: try table(line, trinkets, enhance: enhance)).money
}

private func kind(_ line: String, _ trinkets: [Trinket] = [], enhance: [String: Enhancement] = [:]) throws -> HandKind {
    FairScoring.classify(cards(line), in: try table(line, trinkets, enhance: enhance)).kind
}

private func auction(_ rule: Auctioneer) -> (inout FairState) -> Void {
    { state in
        state.stage = .auction
        state.auctioneer = rule
    }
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
}

@Suite struct FairTests {
    @Test func everyKindOfHandIsRecognised() throws {
        #expect(try kind("Ac") == .highCard)
        #expect(try kind("Kc Ke") == .pair)
        #expect(try kind("2o 5c 9o Jc Ko") == .colour)
        #expect(try kind("2p 5e 9p Je Kp") == .colour)
        #expect(try kind("2o 2c 9o Jc Ko") == .colour)
        #expect(try kind("Kc Ke Qc Qe 2o") == .twoPair)
        #expect(try kind("7c 7e 7o") == .trips)
        #expect(try kind("9c 10e Jo Qc Kp") == .straight)
        #expect(try kind("Ac 2e 3o 4c 5p") == .straight)
        #expect(try kind("2o 5o 9o Jo Ko") == .flush)
        #expect(try kind("7c 7e 7o 2c 2e") == .fullHouse)
        #expect(try kind("7c 7e 7o 7p") == .quads)
        #expect(try kind("9o 10o Jo Qo Ko") == .straightFlush)
        #expect(try kind("7c 7e 7o 7p 7c'") == .quints)
        #expect(try kind("Qc Ke Ao 2c 3p") == .highCard)
        #expect(try kind("2p 5o 9p Jc 4e") == .highCard)
    }

    @Test func ruleTrinketsChangeWhatCounts() throws {
        #expect(try kind("Qc Ke Ao 2c 3p", [.carousel]) == .straight)
        #expect(try kind("8c 9e") == .highCard)
        #expect(try kind("8c 9e", [.almostEqual]) == .pair)
        #expect(try kind("Ac 2e", [.almostEqual]) == .pair)
        #expect(try kind("2o 5o 7e 9o Jo") == .highCard)
        #expect(try kind("2o 5o 7e 9o Jo", [.wildSeven]) == .flush)
        #expect(try kind("2o 5c 9o Jc 4e") == .highCard)
        #expect(try kind("2o 5c 9o Jc 4e", [.halfColour]) == .colour)
    }

    @Test func theSumIsExact() throws {
        #expect(try total("Kc Ke") == (12 + 13 + 13) * 2)
        #expect(try total("Ac") == 8 + 15)
        #expect(try total("Kc Ke 2o") == 76, "só o par pontua")
        #expect(try total("2o 5o 9o Jo Ko") == (32 + 2 + 5 + 9 + 11 + 13) * 4)
        #expect(try total("Kc Ke", change: { $0.levels[HandKind.pair.rawValue] = 3 }) == (40 + 26) * 4)
    }

    @Test func enhancementsDependOnThePlaceInTheLine() throws {
        #expect(try total("Kc Ke", enhance: ["Ke": .ribbon]) == (38 + 20) * 2)
        #expect(try total("Ke Kc", enhance: ["Ke": .ribbon]) == (38 + 10) * 2)
        #expect(try total("Kc Ke 2o", enhance: ["Kc": .glitter]) == 38 * (2 + 4))
        #expect(try total("Kc Ke", enhance: ["Ke": .mirror]) == (38 + 13) * 2)
        #expect(try total("Ke Kc", enhance: ["Ke": .mirror]) == 76)
        #expect(try money("Kc Ke", enhance: ["Kc": .coin]) == 2)
        #expect(try money("2o Kc Ke", enhance: ["Kc": .coin]) == 0)
        #expect(try kind("2o 5o 9o Jo Ke", enhance: ["Ke": .chameleon]) == .flush)
        #expect(try kind("Ke 2o 5o 9o Jo", enhance: ["Ke": .chameleon]) == .flush)
        #expect(try total("Kc Ke", enhance: ["Ke": .stamp]) == 76, "naipes diferentes não carimbam")
        #expect(try total("Kc Qc Ke", enhance: ["Kc": .stamp]) == (12 + 13 * 3) * 2)
    }

    @Test func theOrderOfTheLineMatters() throws {
        let rising = "9c 10e Jo Qc Kp", falling = "Kp Qc Jo 10e 9c"
        let base = 36 + 55
        #expect(try total(rising) == base * 4)
        #expect(try total(rising, [.staircase]) == base * (4 + 12))
        #expect(try total(falling, [.staircase]) == base * 4)
        #expect(try total(falling, [.downhill]) == (base + 100) * 4)
        #expect(try total(rising, [.checkedCloth]) == (base + 54) * 4)
        #expect(try total(rising, [.neighbours]) == base * (4 + 20))
        #expect(try total("Kc Ke", [.twins]) == (38 + 13) * 2)
        #expect(try total("7c 7e 7o", [.filling]) == (30 + 7 * 5) * 3)
        #expect(try total("Kc 2o 3e", [.vanguard]) == (8 + 13 + 70) * 5)
        #expect(try total("Kc Ke", [.vanguard]) == 76, "empatar não é ser a maior")
        #expect(try total(falling, [.tailLight]) == base * (4 + 12))
        #expect(try total("Ke Kc", [.farewell]) == (38 + 26) * 2)
        #expect(try total("Ke Kc", [.ringToss]) == (38 + 30) * 2)
        #expect(try total("Kc Ke", [.ringToss]) == 76)
        #expect(try total("Kc Kp", [.greasyPole]) == (38 + 12) * 2)
        #expect(try total("Kc Ac", [.loveNote]) == 23 * 6)
        #expect(try money("Ke Ko", [.fishing]) == 2)
        #expect(try money("Ko Ke", [.fishing]) == 0)
        #expect(try total("Kc 5e 5o", [.peanutBrittle]) == 22 * (2 + 12))
        #expect(try total("Kc Qc Ke Qe", [.cornQueen]) == 925, "74 × (2 × 2,5 × 2,5)")
        #expect(try total("2o Ac", [.candyApple]) == 46)
        #expect(try total("7c 7e", [.luckySeven]) == (12 + 14) * 2)
        #expect(try total("7c 7e Ao", [.luckySeven]) == (12 + 14) * 22)
    }

    @Test func theSumOfTheValuesUnlocksTrinkets() throws {
        #expect(try total("Ac 6e", [.twentyOne]) == 23 * 4)
        #expect(try total("Jc 9e", [.roundSum]) == 19 * 2)
        #expect(try total("2c", [.lightWeight]) == 10 * 15)
        #expect(try total("Ac Ae Ao Kc", [.fullPlate]) == (30 + 45 + 80) * 3)
        #expect(try total("5c 2e", [.primeNumber]) == 13 * 13)
        #expect(try total("4c", [.evenSum]) == 12 + 40)
        #expect(try total("3c", [.oddSum]) == 11 * 8)
        #expect(try total("9c 10e Jo Qc Kp", [.shortHop]) == 91 * 8)
        #expect(try total("Ac 2e", [.bothEnds]) == 23 + 100)
    }

    @Test func handsAndTheWayTheyLineUp() throws {
        #expect(try total("Kc 5o Ke", [.bookends]) == 38 * 14)
        #expect(try total("Kc Ke 5o", [.bookends]) == 76)
        #expect(try total("9c 10e Jo Qc Kp", [.squareDance]) == 91 * 10)
        #expect(try total("Kp Qc Jo 10e 9c", [.squareDance]) == 91 * 10)
        #expect(try total("10e 9c Jo Qc Kp", [.squareDance]) == 91 * 4)
        #expect(try total("Kc Qc Ke Qe", [.twoStep]) == 74 * 6)
        #expect(try total("Kc Ke Qc Qe", [.twoStep]) == 74 * 2)
        #expect(try total("2o 5o 9o Jo Ko", [.uniform]) == (72 + 120) * 4)
        #expect(try total("7c 7e 7o 2c 2e", [.huddle]) == (69 + 60) * 10)
        #expect(try total("7c 2c 7e 2e 7o", [.huddle]) == 69 * 4)
        #expect(try total("2o 5o 9o Jo Ko", [.redString]) == 72 * 16)
        #expect(try total("2e 5e 9e Je Ke", [.nightParty]) == (72 + 100) * 4)
    }

    @Test func heldCardsCount() throws {
        #expect(try total("Kc Ke", [.savedPlate], held: "Ko") == 38 * 12)
        #expect(try total("Kc Ke", [.cheerleaders], held: "2c 3c 4p") == (38 + 30) * 2)
        #expect(try total("Kc Ke", [.upTheSleeve], held: "4c 4e") == 136, "76 × 1,8 = 136,8")
        #expect(try total("Kc Ke", [.backRow], held: "2o 3o") == 152)
        #expect(try total("Kc Ke", [.backRow], held: "Ao") == 76)
    }

    @Test func theRoundSoFarCounts() throws {
        #expect(try total("7c 7e 7o", [.crescendo], change: { $0.lastKind = .pair }) == 51 * 6)
        #expect(try total("Kc Ke", [.crescendo], change: { $0.lastKind = .trips }) == 76)
        #expect(try total("7c 7e 7o", [.repertoire], change: { $0.kindsThisRound = [.pair, .pair] }) == 51 * 13)
        #expect(try total("Kc Ke", [.halfway], change: { $0.score = $0.target / 2 }) == 38 * 17)
        #expect(try total("Kc Ke", [.comeback], change: { $0.kindsThisRound = [.pair] }) == 190)
        #expect(try total("Kc Ke", [.comeback]) == 76, "na primeira mão não há virada")
        #expect(try total("Kc Ke", [.countedCoins]) == 38 * 11)
        #expect(try total("Kc Ke", [.countedCoins], change: { $0.money = 7 }) == 76)
        #expect(try total("Kc Ke", [.kitty], change: { $0.money = 4 }) == 152)
        #expect(try total("Kc Ke", [.kitty], change: { $0.money = 5 }) == 76)
        #expect(try money("9c 10e Jo", [.tip]) == 1)
        #expect(try money("Jo 10e 9c", [.tip]) == 0)
    }

    @Test func thePlaceOfTheTrinketMatters() throws {
        // Três prendas; as duas de enchimento não mexem nesta conta.
        #expect(try total("Kc Ke", [.gate, .tip, .haggle]) == 38 * 10)
        #expect(try total("Kc Ke", [.tip, .haggle, .gate]) == 76)
        #expect(try total("Kc Ke", [.tip, .haggle, .backOfSquare]) == (38 + 40) * 2)
        #expect(try total("Kc Ke", [.tip, .middleStall, .haggle]) == 152)
        #expect(try total("Kc Ke", [.middleStall, .tip]) == 76)
        // "+" antes do "×" rende mais.
        #expect(try total("Kc Ke", [.repertoire, .kitty]) == 38 * 14)
        #expect(try total("Kc Ke", [.kitty, .repertoire]) == 38 * 9)
    }

    @Test func halvesStayExactAndRoundDownOnce() throws {
        // Damas depois de reis: 2 × 2,5 × 2,5 = 12,5 e depois × 1,8 = 22,5; 74 × 22,5 = 1665.
        #expect(try total("Kc Qc Ke Qe", [.cornQueen, .upTheSleeve], held: "4c 4e") == 1665)
    }

    @Test func countingAgainRepeatsEverythingOnTheCard() throws {
        #expect(try total("Kc Ke", [.twins], enhance: ["Ke": .ribbon]) == (12 + 13 + (13 + 20) * 2) * 2)
    }

    @Test func theAuctionChangesTheSum() throws {
        let falling = "Kp Qc Jo 10e 9c"
        #expect(try total(falling, change: auction(.ladder)) == (36 + 13) * 4)
        #expect(try total("Kc Ko", change: auction(.checkers)) == 25 * 2)
        #expect(try total("Kc Ke", change: auction(.checkers)) == 76)
        #expect(try total("Kc Ke", change: auction(.leader)) == 25 * 2)
        #expect(try total("9c 10e Jo Qc Kp", change: auction(.shortCounter)) == 66 * 4)
        #expect(try total("Kc Ke", change: auction(.ceiling)) == 22 * 2)
        #expect(try total("Kc Ke", change: {
            auction(.weariness)(&$0)
            $0.kindsThisRound = [.pair, .pair]
        }) == 42, "76 × 9/16 = 42,75")
        #expect(try total("Ac Ae Ko", change: auction(.highSum)) == 42)
        #expect(try total("Kc Ke", change: auction(.smallHands)) == 38)
        // Fora do leilão a regra não vale.
        #expect(try total("Kc Ke", change: { $0.auctioneer = .smallHands }) == 76)
    }

    @Test func tollAndCleanTableActOnTheRound() throws {
        var state = try table("2c 3e 4p 9o")
        auction(.toll)(&state)
        state.money = 5
        state = try #require(Rules.applying(.discard(cards("2c")), to: state))
        #expect(state.money == 3 && state.discardsLeft == 2 && state.hasDiscarded)

        state = try Rules.newGame(options: FairOptions(), seed: 3)
        auction(.cleanTable)(&state)
        state.target = 100_000
        let before = state.hand
        state = try #require(Rules.applying(.play([before[0]]), to: state))
        #expect(state.hand.count == 9 && Set(state.hand).isDisjoint(with: before))
    }

    @Test func growingTrinketsGrow() throws {
        var state = try table("9c 10e Jo Kc Ke 2o", [.embers, .bingoCard, .houseRecord, .vow])
        state.target = 100_000
        state = try #require(Rules.applying(.play(cards("9c 10e Jo")), to: state))
        #expect(state.trinkets[0].counter == 1, "a brasa conta a fila que a acende")
        #expect(state.lastTally?.steps.contains { $0.effect == .mult(2) } == true)
        #expect(state.trinkets[1].counter.nonzeroBitCount == 3)
        #expect(state.trinkets[2].counter == 1)
        state = try #require(Rules.applying(.play(cards("Kc Ke 2o")), to: state))
        #expect(state.trinkets[1].counter.nonzeroBitCount == 5, "cada número marca uma vez só")

        // A promessa cresce ao vencer sem descartar e zera no descarte.
        state.target = 1
        state.score = 0
        state = try #require(Rules.applying(.play([state.hand[0]]), to: state))
        #expect(state.trinkets[3].counter == 1)
        state = try #require(Rules.applying(.leaveShop, to: state))
        state = try #require(Rules.applying(.discard([state.hand[0]]), to: state))
        #expect(state.trinkets[3].counter == 0)

        #expect(try total("Kc Ke", change: { $0.trinkets = [OwnedTrinket(.maypole, counter: 2)] }) == 121, "76 × 1,6")
        #expect(try total("Kc Ke", [.album], enhance: ["2c": .coin, "3c": .stamp, "4c": .coin]) == 38 * 10)
    }

    @Test func noTrinketIsUseless() throws {
        var random = SeededGenerator(seed: 5)
        var idle = Set(Trinket.allCases)
        let everyCard = [Card].decks(1)
        for seed in 0..<20_000 where !idle.isEmpty {
            var drawn = Array(random.shuffled(everyCard).prefix(9))
            if seed % 2 == 0 { drawn = Array(random.shuffled(everyCard.filter { $0.suit == drawn[0].suit }).prefix(9)) }
            if seed % 3 == 0 {
                drawn = Array(random.shuffled(everyCard.filter { $0.rank!.rawValue <= 3 || $0.rank! >= .queen }).prefix(9))
            }
            var state = try table("2c")
            state.hand = drawn
            state.money = random.int(below: 20)
            state.handsLeft = 1 + random.int(below: 3)
            state.lastKind = .highCard
            state.kindsThisRound = [.highCard]
            state.score = random.int(below: 250)
            if seed % 5 == 0 { state.deck[0].enhancement = .coin }
            var played = Array(drawn.prefix(1 + random.int(below: 5)))
            if seed % 4 == 1 { played.sort { $0.rank!.rawValue < $1.rank!.rawValue } }
            for trinket in idle {
                var with = state
                with.trinkets = [OwnedTrinket(.tip), OwnedTrinket(trinket, counter: 2), OwnedTrinket(.haggle)]
                var without = with
                without.trinkets.remove(at: 1)
                if trinket == .tip || trinket == .haggle {
                    with.trinkets = [OwnedTrinket(trinket)]
                    without.trinkets = []
                }
                let a = FairScoring.score(played, in: with), b = FairScoring.score(played, in: without)
                if a.total != b.total || a.money != b.money || a.kind != b.kind || a.scoring != b.scoring
                    || with.handSize != without.handSize || with.handsPerRound != without.handsPerRound
                    || with.discardsPerRound != without.discardsPerRound {
                    idle.remove(trinket)
                }
            }
        }
        // Estas só aparecem no prêmio, no descarte e na barraca, conferidos nos outros testes.
        #expect(idle.subtracting([.bigSpender, .haggle, .houseGift, .cleanSwap]).isEmpty, "\(idle)")
    }

    @Test func theRewardIsExact() throws {
        var state = try table("Kc Ke 3p")
        state.money = 10
        state.target = 200
        state.score = 300
        state = try #require(Rules.applying(.play(cards("Kc Ke")), to: state))
        #expect(state.isShopping)
        // 376 pontos: 88% acima da meta, três quartos inteiros; duas mãos sobraram.
        #expect(state.lastReward == Reward(stage: 4, hands: 4, surplus: 3))
        #expect(state.money == 21)

        state = try table("Kc Ke 3p", [.bigSpender])
        state.target = 200
        state.score = 500
        state = try #require(Rules.applying(.play(cards("Kc Ke")), to: state))
        #expect(state.lastReward?.surplus == 8)

        state = try table("Kc Ke 3p", [.sackRace])
        state.target = 1
        state.discardsLeft = 5
        state = try #require(Rules.applying(.play(cards("Kc Ke")), to: state))
        #expect(state.lastReward?.extra == -2)
    }

    @Test func theShopSellsAndTheNextRoundDeals() throws {
        var state = try table("Ac Ae", [.haggle])
        state.target = 1
        state = try #require(Rules.applying(.play(cards("Ac Ae")), to: state))
        state.money = 100
        #expect(state.offers.count == 4 && state.rerollPrice == 2)
        guard case .trinket(let trinket) = state.offers[0].item else { return #expect(Bool(false)) }
        #expect(state.offers[0].price == trinket.price)
        state = try #require(Rules.applying(.buy(0), to: state))
        #expect(state.money == 100 - trinket.price && state.trinkets.last?.kind == trinket)
        #expect(Rules.applying(.buy(0), to: state) == nil)
        state = try #require(Rules.applying(.sell(1), to: state))
        #expect(state.money == 100 - trinket.price + trinket.sellPrice)
        state = try #require(Rules.applying(.reroll, to: state))
        #expect(state.rerollPrice == 3 && !state.offers[0].isSold)
        state = try #require(Rules.applying(.leaveShop, to: state))
        #expect(state.stage == .punch && state.hand.count == 9 && state.score == 0 && !state.isShopping)
        #expect(state.target == Rules.target(night: 1, stage: .punch, difficulty: .normal))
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

    @Test func theMaypoleGrowsOnlyWhenTheFirstHandWins() throws {
        var state = try table("Kc Ke 3p 4p", [.maypole])
        state.target = 1
        let won = try #require(Rules.applying(.play(cards("Kc Ke")), to: state))
        #expect(won.trinkets[0].counter == 1)
        state.kindsThisRound = [.highCard]
        let late = try #require(Rules.applying(.play(cards("Kc Ke")), to: state))
        #expect(late.trinkets[0].counter == 0)
    }

    @Test func aCleanSwapCostsNoDiscard() throws {
        var state = try table("2c 3o 4c 5o 6c 7p", [.cleanSwap])
        state = try #require(Rules.applying(.discard(cards("2c 3o 4c 5o 6c")), to: state))
        #expect(state.discardsLeft == 3 && state.hasDiscarded)

        for mixed in ["2c 3o 4c 5o 7p", "2c 3o 4c 5o"] {
            let start = try table("2c 3o 4c 5o 6c 7p", [.cleanSwap])
            #expect(Rules.applying(.discard(cards(mixed)), to: start)?.discardsLeft == 2)
        }
    }

    @Test func theHouseGiftRaisesTheMostPlayedHandEachNight() throws {
        var state = try table("2c 3e", [.houseGift])
        state.isShopping = true
        state.stage = .auction
        state.plays[HandKind.pair.rawValue] = 3
        state.plays[HandKind.trips.rawValue] = 1
        let next = try #require(Rules.applying(.leaveShop, to: state))
        #expect(next.night == 2 && next.levels[HandKind.pair.rawValue] == 2)
        #expect(next.levels[HandKind.trips.rawValue] == 1)

        state.stage = .popcorn
        let sameNight = try #require(Rules.applying(.leaveShop, to: state))
        #expect(sameNight.levels[HandKind.pair.rawValue] == 1)
    }

    @Test func theExtraTokenRaisesTheTargetShownAndDealt() throws {
        var state = try table("2c 3e", [.extraToken])
        state.isShopping = true
        let plain = Rules.target(night: 1, stage: .punch, difficulty: .normal)
        #expect(Rules.nextRound(after: state).target == plain * 11 / 10)
        let next = try #require(Rules.applying(.leaveShop, to: state))
        #expect(next.target == plain * 11 / 10 && next.handsLeft == 4)
        state.trinkets = []
        #expect(Rules.nextRound(after: state).target == plain)
    }

    @Test func theTargetsAreExact() {
        #expect(Rules.target(night: 1, stage: .popcorn, difficulty: .normal) == 250)
        #expect(Rules.target(night: 7, stage: .auction, difficulty: .normal) == 99_000)
        #expect(Rules.target(night: 7, stage: .auction, difficulty: .easy) == 28_600)
        #expect(Rules.target(night: 7, stage: .auction, difficulty: .hard) == 138_600)
    }

    @Test func theLastHandShortOfTheTargetLoses() throws {
        var state = try table("2c 3e")
        state.target = 1_000
        state.handsLeft = 1
        state = try #require(Rules.applying(.play(cards("2c")), to: state))
        #expect(Rules.status(of: state) == .finished(.lost))
    }

    @Test func theDecksStartAsAnnounced() throws {
        let magic = try Rules.newGame(options: FairOptions(deck: .magician), seed: 4)
        #expect(magic.deck.count { $0.enhancement == .chameleon } == 8)
        let godmother = try Rules.newGame(options: FairOptions(deck: .godmother), seed: 4)
        #expect(godmother.trinkets.count == 1 && godmother.trinkets[0].kind.rarity == .common)
        #expect(try Rules.newGame(options: FairOptions(deck: .short), seed: 4).deck.count == 36)
    }

    @Test func randomGamesEndAndSurviveSaving() throws {
        for seed in UInt64(1)...60 {
            let options = FairOptions(difficulty: .easy, deck: FairOptions.Deck.allCases[Int(seed) % 4])
            let match = try checkRules(
                Rules.self, options: options, seed: seed, maxMoves: 600, choose: anyMove,
                invariant: { state in
                    #expect(state.money >= 0 && state.trinkets.count <= FairState.trinketSlots)
                    #expect(Set(state.deck.map(\.card)).count == state.deck.count)
                    #expect(state.hand.count <= 13 && Set(state.hand).count == state.hand.count)
                })
            #expect(match.status.isFinished, "semente \(seed)")
        }
    }

    @Test func seedIsStableForever() throws {
        let state = try Rules.newGame(options: FairOptions(), seed: 7)
        #expect(state.hand.map(\.description) == ["6♠", "J♣", "J♥", "K♣", "3♥", "Q♦", "4♥", "A♣", "7♥"])
        #expect(state.auctioneer == .cleanTable)
    }
}
