import CardCore
import SuiteCore

/// Quermesse: forme mãos de pôquer para bater a meta de cada rodada e gaste o prêmio em prendas.
public enum FairRules: GameRules {
    public typealias Options = FairOptions
    public typealias State = FairState
    public typealias Move = FairMove

    public static let rulesVersion = 1
    public static let defaultOptions = FairOptions()

    /// Meta da primeira rodada de cada noite.
    static let nightTargets = [300, 800, 2_000, 4_500, 9_000, 17_000, 32_000, 60_000]
    static let startingMoney = 4

    public static func target(night: Int, stage: Stage, difficulty: FairOptions.Difficulty, rule: Auctioneer?) -> Int {
        var value = nightTargets[night - 1] * [2, 3, 4][stage.rawValue] / 2
        value = value * [6, 10, 14][FairOptions.Difficulty.allCases.firstIndex(of: difficulty)!] / 10
        if rule == .greedy { value = value * 3 / 2 }
        return value
    }

    public static func newGame(options: FairOptions, seed: UInt64) throws -> FairState {
        var random = SeededGenerator(seed: seed)
        let auctioneer = random.element(of: Auctioneer.allCases)!
        var state = FairState(
            difficulty: options.difficulty, deckStyle: options.deck, deck: deck(options.deck),
            money: startingMoney + (options.deck == .rich ? 12 : 0), auctioneer: auctioneer, random: random)
        state.seenAuctioneers = [auctioneer]
        deal(&state)
        return state
    }

    static func deck(_ style: FairOptions.Deck) -> [FairCard] {
        let cards: [Card] =
            switch style {
            case .plain, .rich: .decks(1)
            case .short: [Card].decks(1).filter { $0.rank == .ace || $0.rank! >= .six }
            case .twoSuits: [Card].decks(2).filter { $0.suit == .hearts || $0.suit == .spades }
            }
        return cards.map { FairCard($0) }
    }

    public static func status(of state: FairState) -> GameStatus {
        state.isWon ? .finished(.solved) : state.isLost ? .finished(.lost) : .playing
    }

    /// Jogadas que mostram cartas ou ofertas ainda escondidas.
    public static func reveals(_ move: FairMove, from old: FairState, to new: FairState) -> Bool {
        switch move {
        case .play, .discard, .reroll, .leaveShop: true
        case .buy(let number):
            if case .pack = old.offers[number].item { true } else { false }
        default: false
        }
    }

    // MARK: Jogadas

    public static func applying(_ move: FairMove, to state: FairState) -> FairState? {
        guard status(of: state) == .playing else { return nil }
        var next = state
        switch move {
        case .play(let cards):
            guard canPlay(cards, in: state) else { return nil }
            play(cards, &next)
        case .discard(let cards):
            guard !state.isShopping, state.discardsLeft > 0, isSelection(cards, in: state) else { return nil }
            next.discardsLeft -= 1
            for number in next.trinkets.indices where next.trinkets[number].kind == .raffle {
                next.trinkets[number].counter += cards.count
            }
            replace(cards, &next)
            // Sem carta na mão nem no monte, não há como continuar.
            if next.hand.isEmpty { next.isLost = true }
        case .sell(let number):
            guard state.trinkets.indices.contains(number) else { return nil }
            next.money += next.trinkets.remove(at: number).kind.sellPrice
        case .shift(let number, let by):
            guard state.trinkets.indices.contains(number), abs(by) == 1,
                  state.trinkets.indices.contains(number + by)
            else { return nil }
            next.trinkets.swapAt(number, number + by)
        case .buy(let number):
            guard buy(number, &next) else { return nil }
        case .reroll:
            guard state.isShopping, state.pending == nil, state.money >= state.rerollPrice else { return nil }
            next.money -= next.rerollPrice
            next.rerollPrice += 1
            stock(&next)
        case .leaveShop:
            guard state.isShopping, state.pending == nil else { return nil }
            advance(&next)
        case .pick(let card):
            guard pick(card, &next) else { return nil }
        case .skip:
            guard state.pending != nil else { return nil }
            next.pending = nil
        }
        return next
    }

    /// De uma a cinco cartas diferentes, todas na mão.
    private static func isSelection(_ cards: [Card], in state: FairState) -> Bool {
        (1...FairState.cardsPerHand).contains(cards.count) && Set(cards).count == cards.count
            && cards.allSatisfy(state.hand.contains)
    }

    public static func canPlay(_ cards: [Card], in state: FairState) -> Bool {
        guard !state.isShopping, state.handsLeft > 0, isSelection(cards, in: state) else { return false }
        // Com o monte no fim, pode não haver cinco cartas: aí vale jogar todas.
        if state.rule == .fiveOnly, cards.count < min(FairState.cardsPerHand, state.hand.count) { return false }
        if state.rule == .noRepeat, state.kindsThisRound.contains(FairScoring.classify(cards, in: state).kind) {
            return false
        }
        return true
    }

    private static func play(_ cards: [Card], _ state: inout FairState) {
        let (kind, _, traits) = FairScoring.classify(cards, in: state)
        state.streak = state.lastKind == kind ? state.streak + 1 : 1
        // O que cresce com a mão cresce antes de contar.
        for number in state.trinkets.indices {
            switch state.trinkets[number].kind {
            case .bonfire where traits.hasPair: state.trinkets[number].counter += 1
            case .bingo where cards.count == 5: state.trinkets[number].counter += 1
            default: break
            }
        }
        if state.rule == .tax { state.money = max(0, state.money - 2) }
        let tally = FairScoring.score(cards, in: state)
        state.handsLeft -= 1
        state.handsPlayed += 1
        state.money += tally.money
        state.score += tally.total
        state.bestHand = max(state.bestHand, tally.total)
        state.plays[kind.rawValue] += 1
        state.kindsThisRound.append(kind)
        state.lastKind = kind
        state.lastTally = tally
        state.lastReward = nil
        replace(cards, &state)
        if state.score >= state.target {
            win(&state)
        } else if state.handsLeft == 0 || state.hand.isEmpty || !hasPlayableHand(state) {
            state.isLost = true
        }
    }

    /// Se ainda há alguma mão que a regra do leilão aceite.
    static func hasPlayableHand(_ state: FairState) -> Bool {
        guard state.rule == .noRepeat else { return true }
        // Basta achar um tipo não usado entre as escolhas de até cinco cartas.
        func search(_ start: Int, _ chosen: [Card]) -> Bool {
            if !chosen.isEmpty, canPlay(chosen, in: state) { return true }
            guard chosen.count < FairState.cardsPerHand else { return false }
            return (start..<state.hand.count).contains { search($0 + 1, chosen + [state.hand[$0]]) }
        }
        return search(0, [])
    }

    private static func replace(_ cards: [Card], _ state: inout FairState) {
        state.hand.removeAll(where: cards.contains)
        fill(&state)
    }

    private static func fill(_ state: inout FairState) {
        while state.hand.count < state.handSize, !state.pile.isEmpty {
            state.hand.append(state.pile.removeFirst())
        }
    }

    /// Começa a rodada da noite e do estágio atuais.
    private static func deal(_ state: inout FairState) {
        state.isShopping = false
        state.score = 0
        state.kindsThisRound = []
        state.lastKind = nil
        state.streak = 0
        state.lastTally = nil
        state.target = target(night: state.night, stage: state.stage, difficulty: state.difficulty, rule: state.rule)
        state.handsLeft = state.handsPerRound
        state.discardsLeft = state.discardsPerRound
        state.pile = state.random.shuffled(state.deck.map(\.card))
        state.hand = []
        fill(&state)
    }

    private static func win(_ state: inout FairState) {
        var reward = Reward(stage: 3 + state.stage.rawValue, hands: state.handsLeft)
        reward.interest = min(state.money / 5, state.has(.savingsBook) ? 10 : 5)
        reward.extra = state.hand.count { state.card($0)?.enhancement == .coin } * 3
        if state.has(.tip) { reward.extra += state.discardsLeft }
        if state.has(.houseprize) { reward.extra += 4 }
        state.money += reward.total
        state.lastReward = reward
        for number in state.trinkets.indices {
            switch state.trinkets[number].kind {
            case .yeast: state.trinkets[number].counter += 1
            case .fireworks where state.stage == .auction: state.trinkets[number].counter += 1
            default: break
            }
        }
        if state.night == FairState.nights, state.stage == .auction {
            state.isWon = true
            return
        }
        state.isShopping = true
        state.rerollPrice = 4
        stock(&state)
    }

    private static func advance(_ state: inout FairState) {
        if let next = Stage(rawValue: state.stage.rawValue + 1) {
            state.stage = next
        } else {
            state.night += 1
            state.stage = .popcorn
            var choices = Auctioneer.allCases.filter { !state.seenAuctioneers.contains($0) }
            if choices.isEmpty { choices = Auctioneer.allCases }
            state.auctioneer = state.random.element(of: choices)!
            state.seenAuctioneers.append(state.auctioneer)
        }
        state.offers = []
        deal(&state)
    }

    // MARK: Barraca

    /// Duas prendas, uma receita e um serviço de carta.
    private static func stock(_ state: inout FairState) {
        let discount = state.has(.haggle) ? 1 : 0
        var offers: [Offer] = []
        var taken = Set(state.trinkets.map(\.kind))
        for _ in 0..<2 {
            let roll = state.random.int(below: 100)
            let rarity: Trinket.Rarity = roll < 68 ? .common : roll < 93 ? .uncommon : .rare
            let pool = Trinket.allCases.filter { $0.rarity == rarity && !taken.contains($0) }
            guard let trinket = state.random.element(of: pool) else { continue }
            taken.insert(trinket)
            offers.append(Offer(item: .trinket(trinket), price: max(1, trinket.price - discount)))
        }
        // Os tipos que dependem de cartas acrescentadas só aparecem depois de jogados.
        let kinds = HandKind.allCases.filter { $0 <= .straightFlush || state.plays[$0.rawValue] > 0 }
        offers.append(Offer(item: .recipe(state.random.element(of: kinds)!), price: max(1, 3 - discount)))
        switch state.random.int(below: 3) {
        case 0: offers.append(Offer(item: .pack(pack(&state)), price: max(1, 4 - discount)))
        case 1 where state.deck.count > 20: offers.append(Offer(item: .removal, price: max(1, 3 - discount)))
        default:
            let enhancement = state.random.element(of: Enhancement.allCases)!
            offers.append(Offer(item: .enhance(enhancement), price: max(1, 4 - discount)))
        }
        state.offers = offers
    }

    private static func pack(_ state: inout FairState) -> [FairCard] {
        var cards: [FairCard] = []
        while cards.count < 3 {
            let rank = state.random.element(of: Rank.allCases)!, suit = state.random.element(of: Suit.allCases)!
            // Uma cópia a mais precisa de um número de baralho ainda livre.
            var deck = 0
            while state.deck.contains(where: { $0.card == Card(rank, suit, deck: deck) })
                || cards.contains(where: { $0.card == Card(rank, suit, deck: deck) }) { deck += 1 }
            cards.append(FairCard(Card(rank, suit, deck: deck), state.random.element(of: Enhancement.allCases)!))
        }
        return cards
    }

    private static func buy(_ number: Int, _ state: inout FairState) -> Bool {
        guard state.isShopping, state.pending == nil, state.offers.indices.contains(number) else { return false }
        let offer = state.offers[number]
        guard !offer.isSold, state.money >= offer.price else { return false }
        switch offer.item {
        case .trinket(let trinket):
            guard state.trinkets.count < FairState.trinketSlots else { return false }
            state.trinkets.append(OwnedTrinket(trinket))
        case .recipe(let kind): state.levels[kind.rawValue] += 1
        case .pack(let cards): state.pending = .pack(cards)
        case .removal: state.pending = .removal
        case .enhance(let enhancement): state.pending = .enhance(enhancement)
        }
        state.money -= offer.price
        state.offers[number].isSold = true
        return true
    }

    private static func pick(_ card: Card, _ state: inout FairState) -> Bool {
        switch state.pending {
        case .pack(let cards):
            guard let chosen = cards.first(where: { $0.card == card }) else { return false }
            state.deck.append(chosen)
        case .removal:
            guard let index = state.deck.firstIndex(where: { $0.card == card }) else { return false }
            state.deck.remove(at: index)
        case .enhance(let enhancement):
            guard let index = state.deck.firstIndex(where: { $0.card == card }) else { return false }
            state.deck[index].enhancement = enhancement
        case nil:
            return false
        }
        state.pending = nil
        return true
    }
}
