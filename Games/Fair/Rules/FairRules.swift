import CardCore
import SuiteCore

/// Quermesse: forme mãos de pôquer para bater a meta de cada rodada e gaste o prêmio em prendas.
public enum FairRules: GameRules {
    public typealias Options = FairOptions
    public typealias State = FairState
    public typealias Move = FairMove

    public static let rulesVersion = 2
    public static let defaultOptions = FairOptions()

    /// Meta da primeira rodada de cada noite.
    static let nightTargets = [250, 700, 1_800, 4_500, 10_000, 22_000, 45_000]
    /// A festa mansa sobe mais devagar: cortar só uma fração não bastava, porque as metas quase dobram por noite.
    static let gentleTargets = [150, 400, 900, 2_000, 4_000, 7_500, 13_000]
    static let startingMoney = 6

    /// A meta de uma rodada, sem contar prendas.
    public static func target(night: Int, stage: Stage, difficulty: FairOptions.Difficulty) -> Int {
        let targets = difficulty == .easy ? gentleTargets : nightTargets
        let value = targets[night - 1] * [10, 14, 22][stage.rawValue] / 10
        return difficulty == .hard ? value * 14 / 10 : value
    }

    /// A rodada que começa quando a barraca fechar, com a meta já mudada pelas prendas que o jogador tem.
    public static func nextRound(after state: FairState) -> (stage: Stage, target: Int) {
        let next = Stage(rawValue: state.stage.rawValue + 1)
        let stage = next ?? .popcorn
        let night = min(FairState.nights, next == nil ? state.night + 1 : state.night)
        return (stage, goal(night: night, stage: stage, state: state))
    }

    private static func goal(night: Int, stage: Stage, state: FairState) -> Int {
        let value = target(night: night, stage: stage, difficulty: state.difficulty)
        return state.has(.extraToken) ? value * 11 / 10 : value
    }

    public static func newGame(options: FairOptions, seed: UInt64) throws -> FairState {
        var random = SeededGenerator(seed: seed)
        let auctioneer = random.element(of: Auctioneer.allCases)!
        var state = FairState(
            difficulty: options.difficulty, deckStyle: options.deck, deck: deck(options.deck),
            money: startingMoney, auctioneer: auctioneer, random: random)
        state.seenAuctioneers = [auctioneer]
        switch options.deck {
        case .magician:
            for index in state.random.shuffled(Array(state.deck.indices)).prefix(8) {
                state.deck[index].enhancement = .chameleon
            }
        case .godmother:
            let gifts = Trinket.allCases.filter { $0.rarity == .common }
            state.trinkets = [OwnedTrinket(state.random.element(of: gifts)!)]
        case .plain, .short: break
        }
        deal(&state)
        return state
    }

    static func deck(_ style: FairOptions.Deck) -> [FairCard] {
        var cards = [Card].decks(1)
        if style == .short { cards = cards.filter { $0.rank == .ace || $0.rank! >= .six } }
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
            let isFree = state.has(.cleanSwap) && cards.count == 5 && Set(cards.map(\.suit!.isRed)).count == 1
            if !isFree { next.discardsLeft -= 1 }
            next.hasDiscarded = true
            if state.rule == .toll { next.money = max(0, next.money - 2) }
            for number in next.trinkets.indices where next.trinkets[number].kind == .vow {
                next.trinkets[number].counter = 0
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
        !state.isShopping && state.handsLeft > 0 && isSelection(cards, in: state)
    }

    private static func play(_ cards: [Card], _ state: inout FairState) {
        let line = cards.compactMap(state.card)
        // O que cresce com a fila cresce antes de contar.
        for number in state.trinkets.indices {
            switch state.trinkets[number].kind {
            case .embers where FairScoring.isRising(line): state.trinkets[number].counter += 1
            case .bingoCard:
                for card in line { state.trinkets[number].counter |= 1 << (card.card.rank!.rawValue - 1) }
            default: break
            }
        }
        let tally = FairScoring.score(cards, in: state)
        if tally.total > state.bestHand {
            for number in state.trinkets.indices where state.trinkets[number].kind == .houseRecord {
                state.trinkets[number].counter += 1
            }
        }
        state.handsLeft -= 1
        state.handsPlayed += 1
        state.money += tally.money
        state.score += tally.total
        state.bestHand = max(state.bestHand, tally.total)
        state.plays[tally.kind.rawValue] += 1
        state.kindsThisRound.append(tally.kind)
        state.lastKind = tally.kind
        state.lastTally = tally
        state.lastReward = nil
        if state.rule == .cleanTable { state.hand = [] }
        replace(cards, &state)
        if state.score >= state.target {
            win(&state)
        } else if state.handsLeft == 0 || state.hand.isEmpty {
            state.isLost = true
        }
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
        state.hasDiscarded = false
        state.lastTally = nil
        state.target = goal(night: state.night, stage: state.stage, state: state)
        state.handsLeft = state.handsPerRound
        state.discardsLeft = state.discardsPerRound
        state.pile = state.random.shuffled(state.deck.map(\.card))
        state.hand = []
        fill(&state)
    }

    private static func win(_ state: inout FairState) {
        var reward = Reward(stage: [4, 5, 7][state.stage.rawValue], hands: 2 * state.handsLeft)
        let (step, cap) = state.has(.bigSpender) ? (20, 8) : (25, 4)
        reward.surplus = min(cap, (state.score - state.target) * 100 / max(1, state.target) / step)
        if state.has(.sackRace) { reward.extra = -2 }
        state.money += reward.total
        state.lastReward = reward
        for number in state.trinkets.indices {
            switch state.trinkets[number].kind {
            // Vencida logo na primeira mão.
            case .maypole where state.kindsThisRound.count == 1: state.trinkets[number].counter += 1
            case .vow where !state.hasDiscarded: state.trinkets[number].counter += 1
            default: break
            }
        }
        if state.night == FairState.nights, state.stage == .auction {
            state.isWon = true
            return
        }
        state.isShopping = true
        state.rerollPrice = state.has(.haggle) ? 2 : 4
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
            if state.has(.houseGift), let most = state.plays.max(), most > 0 {
                state.levels[state.plays.lastIndex(of: most)!] += 1
            }
        }
        state.offers = []
        deal(&state)
    }

    // MARK: Barraca

    /// Duas prendas, uma receita e um serviço de carta.
    private static func stock(_ state: inout FairState) {
        var offers: [Offer] = []
        var taken = Set(state.trinkets.map(\.kind))
        for _ in 0..<2 {
            let roll = state.random.int(below: 100)
            let rarity: Trinket.Rarity = roll < 65 ? .common : roll < 92 ? .uncommon : .rare
            let pool = Trinket.allCases.filter { $0.rarity == rarity && !taken.contains($0) }
            guard let trinket = state.random.element(of: pool) else { continue }
            taken.insert(trinket)
            offers.append(Offer(item: .trinket(trinket), price: trinket.price))
        }
        // A quina depende de cartas acrescentadas: a receita só aparece depois de jogada.
        let kinds = HandKind.allCases.filter { $0 < .quints || state.plays[$0.rawValue] > 0 }
        offers.append(Offer(item: .recipe(state.random.element(of: kinds)!), price: 3))
        switch state.random.int(below: 3) {
        case 0: offers.append(Offer(item: .pack(pack(&state)), price: 4))
        case 1 where state.deck.count > 20: offers.append(Offer(item: .removal, price: 3))
        default:
            let enhancement = state.random.element(of: Enhancement.allCases)!
            offers.append(Offer(item: .enhance(enhancement), price: 4))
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
