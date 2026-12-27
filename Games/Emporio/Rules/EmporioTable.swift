import SuiteCore

/// Um empório: as mercadorias no caixa, o que a prateleira rende, a fama e as encomendas.
public struct EmporioShop: Codable, Hashable, Sendable {
    /// Uma carta guardada. As tiradas do monte só o dono conhece.
    public struct Order: Codable, Hashable, Sendable {
        /// `nil` se quem olha não pode saber qual é.
        public internal(set) var card: Int?
        public let tier: Int
        public let isSecret: Bool
    }

    public internal(set) var goods = Goods()
    /// Quantas mercadorias de cada tipo a prateleira dá de desconto em toda compra.
    public internal(set) var yield = Goods()
    public internal(set) var fame = 0
    public internal(set) var cards: [Int] = []
    public internal(set) var orders: [Order] = []
    public internal(set) var guests: [Int] = []

    /// O que falta pagar depois do desconto: mercadorias do caixa e vales. `nil` se não dá.
    public func price(of card: EmporioCard) -> Goods? {
        var price = Goods(), vouchers = 0
        for kind in 0..<Goods.kinds {
            let due = max(0, card.cost[kind] - yield[kind]), paid = min(due, goods[kind])
            price[kind] = paid
            vouchers += due - paid
        }
        guard vouchers <= goods[Goods.voucher] else { return nil }
        price[Goods.voucher] = vouchers
        return price
    }
}

/// Tudo o que um lugar vê na mesa.
public struct EmporioTable: Codable, Hashable, Sendable {
    public static let limit = 10, maxOrders = 3, vouchers = 5
    /// Mercadorias iguais que precisa haver para levar duas.
    public static let pairStock = 4
    /// Rodadas depois das quais a partida acaba de qualquer jeito.
    public static let lastRound = 100

    public let goal: Int
    public internal(set) var shops: [EmporioShop]
    /// Mercadorias no centro da mesa.
    public internal(set) var stock: Goods
    /// Doze lugares, quatro por prateleira do centro, da banca à vitrine. `nil` se o monte acabou.
    public internal(set) var market: [Int?]
    /// Cartas que restam em cada monte.
    public internal(set) var deckCounts: [Int]
    public internal(set) var guests: [Int]
    public internal(set) var turn = 0
    public internal(set) var round = 1
    public internal(set) var isOver = false
    /// Quantos passaram em seguida por não terem o que fazer.
    var passes = 0

    init(players: Int, goal: Int) {
        self.goal = goal
        shops = Array(repeating: EmporioShop(), count: players)
        let each = [4, 5, 7][players - 2]
        stock = Goods([each, each, each, each, each, Self.vouchers])
        market = Array(repeating: nil, count: 12)
        deckCounts = [0, 0, 0]
        guests = []
    }

    // MARK: Legalidade

    /// Se dá para levar isto: até três tipos diferentes, ou duas iguais de uma pilha de quatro ou mais.
    public func canTake(_ goods: Goods) -> Bool {
        guard !isOver, goods[Goods.voucher] == 0, stock.covers(goods) else { return false }
        let counts = (0..<Goods.kinds).map { goods[$0] }.filter { $0 > 0 }
        if counts == [2] { return stock[(0..<Goods.kinds).first { goods[$0] == 2 }!] >= Self.pairStock }
        return (1...3).contains(counts.count) && counts.allSatisfy { $0 == 1 }
    }

    /// Quantas mercadorias é preciso devolver depois de ganhar estas.
    public func excess(adding goods: Goods) -> Int { max(0, shops[turn].goods.total + goods.total - Self.limit) }

    private func canReturn(_ back: Goods, adding goods: Goods) -> Bool {
        back.total == excess(adding: goods) && (shops[turn].goods + goods).covers(back)
    }

    /// O vale que vem com a encomenda, se ainda houver.
    public var voucherGain: Goods { stock[Goods.voucher] > 0 ? Goods(kinds: [Goods.voucher]) : Goods() }

    public func canBuy(_ card: Int) -> Bool {
        guard !isOver, EmporioCard.all.indices.contains(card) else { return false }
        return (market.contains(card) || shops[turn].orders.contains { $0.card == card })
            && shops[turn].price(of: EmporioCard.all[card]) != nil
    }

    public var canOrder: Bool { !isOver && shops[turn].orders.count < Self.maxOrders }

    func isLegal(_ move: EmporioRules.Move) -> Bool {
        switch move {
        case let .take(goods, back): canTake(goods) && canReturn(back, adding: goods)
        case let .buy(card): canBuy(card)
        case let .order(card, back): canOrder && market.contains(card) && canReturn(back, adding: voucherGain)
        case let .orderTop(tier, back):
            canOrder && deckCounts.indices.contains(tier) && deckCounts[tier] > 0 && canReturn(back, adding: voucherGain)
        case .pass: mustPass
        }
    }

    /// Não há nenhuma jogada além de passar.
    public var mustPass: Bool {
        guard !isOver else { return false }
        if (0..<Goods.kinds).contains(where: { stock[$0] > 0 }) { return false }
        if canOrder, market.contains(where: { $0 != nil }) || deckCounts.contains(where: { $0 > 0 }) { return false }
        let mine = market.compactMap { $0 } + shops[turn].orders.compactMap(\.card)
        return !mine.contains { canBuy($0) }
    }

    // MARK: Jogada

    /// Faz uma jogada legal. `draw` tira uma carta do monte daquela prateleira.
    mutating func play(_ move: EmporioRules.Move, draw: (Int) -> Int) {
        passes = move == .pass ? passes + 1 : 0
        switch move {
        case let .take(goods, back):
            exchange(goods, back)
        case let .buy(id):
            let card = EmporioCard.all[id], price = shops[turn].price(of: card)!
            shops[turn].goods = shops[turn].goods - price
            stock = stock + price
            shops[turn].cards.append(id)
            shops[turn].yield[card.good] += 1
            shops[turn].fame += card.fame
            if let slot = market.firstIndex(of: id) {
                refill(slot, draw)
            } else {
                shops[turn].orders.remove(at: shops[turn].orders.firstIndex { $0.card == id }!)
            }
        case let .order(id, back):
            shops[turn].orders.append(.init(card: id, tier: EmporioCard.all[id].tier, isSecret: false))
            refill(market.firstIndex(of: id)!, draw)
            exchange(voucherGain, back)
        case let .orderTop(tier, back):
            deckCounts[tier] -= 1
            shops[turn].orders.append(.init(card: draw(tier), tier: tier, isSecret: true))
            exchange(voucherGain, back)
        case .pass:
            break
        }
        // Um freguês por vez, na ordem da mesa.
        if let slot = guests.firstIndex(where: { shops[turn].yield.covers(EmporioGuest.all[$0].wants) }) {
            shops[turn].guests.append(guests.remove(at: slot))
            shops[turn].fame += EmporioGuest.fame
        }
        turn += 1
        if turn == shops.count {
            turn = 0
            // Todos jogam o mesmo número de vezes.
            if shops.contains(where: { $0.fame >= goal }) || round >= Self.lastRound { isOver = true } else { round += 1 }
        }
        if passes >= shops.count { isOver = true }
    }

    private mutating func exchange(_ gain: Goods, _ back: Goods) {
        shops[turn].goods = shops[turn].goods + gain - back
        stock = stock - gain + back
    }

    private mutating func refill(_ slot: Int, _ draw: (Int) -> Int) {
        let tier = slot / 4
        if deckCounts[tier] > 0 {
            deckCounts[tier] -= 1
            market[slot] = draw(tier)
        } else {
            market[slot] = nil
        }
    }

    /// Fama no alto, e no empate quem precisou de menos produtos.
    var winners: [Int] {
        let ranks = shops.map { $0.fame * 100 - $0.cards.count }, best = ranks.max()!
        return ranks.indices.filter { ranks[$0] == best }
    }
}
