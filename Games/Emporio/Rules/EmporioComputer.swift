import Darwin
import PlayoutKit
import SuiteCore

/// Pesos da estimativa, em pontos de fama.
struct EmporioTaste: Sendable {
    /// Fama, contada em dobro quando a partida se aproxima do fim.
    var fame: Float = 0.6
    /// Quanto rende uma mercadoria por turno, por unidade que os produtos à vista ainda pedem dela.
    var yield: Float = 0.13
    /// Aproximar um freguês.
    var guest: Float = 0.8
    /// Quanto a distância até poder comprar diminui o interesse.
    var distance: Float = 2.2
    /// Um vale na mão.
    var voucher: Float = 0.35
    /// Ocupar um lugar das encomendas.
    var order: Float = 0.5
    /// Vantagem de comprar já, sobre juntar para depois.
    var buy: Float = 2.8
}

/// O Empório visto pela busca. Os montes são só o conjunto de cartas que ninguém viu.
struct EmporioPosition: PlayoutGame {
    typealias Move = EmporioRules.Move

    var table: EmporioTable
    private var unseen: [[Int]]
    let taste: EmporioTaste

    init(table: EmporioTable, taste: EmporioTaste) {
        self.table = table
        self.taste = taste
        var isSeen = Array(repeating: false, count: EmporioCard.all.count)
        for case let card? in table.market { isSeen[card] = true }
        for shop in table.shops {
            for card in shop.cards { isSeen[card] = true }
            for case let card? in shop.orders.map(\.card) { isSeen[card] = true }
        }
        unseen = (0..<3).map { tier in EmporioCard.all.filter { $0.tier == tier && !isSeen[$0.id] }.map(\.id) }
    }

    var mover: Int? { table.isOver ? nil : table.turn }

    /// Dá uma carta qualquer, das que ninguém viu, a cada encomenda secreta.
    mutating func imagine(_ dice: inout PlayoutDice) {
        for seat in table.shops.indices {
            for index in table.shops[seat].orders.indices where table.shops[seat].orders[index].card == nil {
                table.shops[seat].orders[index].card = Self.draw(&unseen[table.shops[seat].orders[index].tier], &dice)
            }
        }
    }

    private static func draw(_ cards: inout [Int], _ dice: inout PlayoutDice) -> Int {
        let index = dice.int(below: cards.count)
        cards.swapAt(index, cards.count - 1)
        return cards.removeLast()
    }

    mutating func play(_ move: Move, _ dice: inout PlayoutDice) {
        var unseen = unseen
        self.unseen = []
        table.play(move) { Self.draw(&unseen[$0], &dice) }
        self.unseen = unseen
    }

    // MARK: Estimativa

    /// Fama e rendimento de um produto para um empório.
    private func value(_ card: EmporioCard, _ shop: EmporioShop, _ demand: InlineArray<5, Float>, _ isLate: Bool) -> Float {
        var value = Float(card.fame) * taste.fame * (isLate ? 1.6 : 1) + 0.15
        value += demand[card.good] * taste.yield * (isLate ? 0.3 : 1) / (1 + 0.35 * Float(shop.yield[card.good]))
        for guest in table.guests {
            let wants = EmporioGuest.all[guest].wants
            guard wants[card.good] > shop.yield[card.good] else { continue }
            var missing = 0
            for kind in 0..<5 { missing += max(0, wants[kind] - shop.yield[kind]) }
            value += taste.guest * 3 / Float(missing)
        }
        return value
    }

    func forEachMove(_ body: (Move, Float) -> Void) {
        forEachScored { move, score in body(move, expf(min(score, 12) * 0.9)) }
    }

    func forEachScored(_ body: (Move, Float) -> Void) {
        let shop = table.shops[table.turn]
        var best = 0
        for other in table.shops { best = max(best, other.fame) }
        let isLate = best * 3 >= table.goal * 2

        // O que os produtos à vista ainda pedem de cada mercadoria.
        var demand = InlineArray<5, Float>(repeating: 0)
        for case let id? in table.market {
            let cost = EmporioCard.all[id].cost
            for kind in 0..<5 { demand[kind] += Float(max(0, cost[kind] - shop.yield[kind])) }
        }

        // Quanto cada mercadoria aproxima dos produtos mais interessantes.
        var need = InlineArray<5, Float>(repeating: 0)
        var second = InlineArray<5, Float>(repeating: 0)
        var orderGain = InlineArray<12, Float>(repeating: 0)
        let voucher = shop.goods[Goods.voucher]
        func consider(_ id: Int, slot: Int?) {
            let card = EmporioCard.all[id], value = value(card, shop, demand, isLate)
            var missing = InlineArray<5, Int>(repeating: 0), total = 0
            for kind in 0..<5 {
                missing[kind] = max(0, card.cost[kind] - shop.yield[kind] - shop.goods[kind])
                total += missing[kind]
            }
            let short = max(0, total - voucher)
            if short == 0 {
                let win: Float = shop.fame + card.fame >= table.goal ? 8 : 0
                body(.buy(id), value * taste.buy + 1 + win)
                return
            }
            let interest = value / (1 + taste.distance * Float(short))
            for kind in 0..<5 where missing[kind] > 0 {
                need[kind] += interest
                if missing[kind] > 1 { second[kind] += interest }
            }
            if let slot { orderGain[slot] = value / (1 + 0.4 * Float(short)) }
        }
        for slot in 0..<12 { if let id = table.market[slot] { consider(id, slot: slot) } }
        for order in shop.orders { if let id = order.card { consider(id, slot: nil) } }

        let held = shop.goods.total
        func back(_ gain: Goods) -> (goods: Goods, cost: Float) {
            var rest = shop.goods + gain, back = Goods(), cost: Float = 0
            for _ in 0..<max(0, held + gain.total - EmporioTable.limit) {
                // Devolve o que menos falta: as sobras de um tipo valem menos.
                var worst = -1, least = Float.infinity
                for kind in 0..<5 where rest[kind] > 0 {
                    let worth = (need[kind] + 0.05 * demand[kind] / 5) / Float(rest[kind]) + 0.02
                    if worth < least { (worst, least) = (kind, worth) }
                }
                if worst < 0 { worst = Goods.voucher }
                rest[worst] -= 1
                back[worst] += 1
                cost += least == .infinity ? taste.voucher : least
            }
            return (back, cost)
        }

        // Três diferentes, ou o que houver.
        var kinds = InlineArray<5, Int>(repeating: 0), count = 0
        for kind in 0..<5 where table.stock[kind] > 0 {
            kinds[count] = kind
            count += 1
        }
        func take(_ goods: Goods, _ gain: Float) {
            let (back, cost) = back(goods)
            // Levar e devolver a mesma coisa não adianta nada.
            body(.take(goods, returning: back), gain - cost)
        }
        if count >= 3 {
            for a in 0..<count - 2 {
                for b in a + 1..<count - 1 {
                    for c in b + 1..<count {
                        take(Goods(kinds: CollectionOfOneToThree(kinds[a], kinds[b], kinds[c])),
                             need[kinds[a]] + need[kinds[b]] + need[kinds[c]] + 0.3)
                    }
                }
            }
        } else if count > 0 {
            var goods = Goods(), gain: Float = 0.1 * Float(count)
            for index in 0..<count {
                goods[kinds[index]] = 1
                gain += need[kinds[index]]
            }
            take(goods, gain)
        }
        for kind in 0..<5 where table.stock[kind] >= EmporioTable.pairStock {
            var goods = Goods()
            goods[kind] = 2
            take(goods, need[kind] + second[kind] + 0.2)
        }

        if table.canOrder {
            let gain = table.voucherGain, (back, cost) = back(gain)
            let bonus = (gain.isEmpty ? 0 : taste.voucher) - cost - taste.order * Float(1 + shop.orders.count)
            for slot in 0..<12 where orderGain[slot] > 0 {
                body(.order(table.market[slot]!, returning: back), orderGain[slot] * 0.6 + bonus)
            }
            for tier in 0..<3 where table.deckCounts[tier] > 0 {
                body(.orderTop(tier, returning: back), bonus - 0.4)
            }
        }
        if table.mustPass { body(.pass, 0) }
    }

    func quickMove(_ dice: inout PlayoutDice, noise: Float) -> Move? {
        var best: Move?, bestScore = -Float.infinity
        forEachScored { move, score in
            let score = score + dice.unit() * noise
            if score > bestScore { (best, bestScore) = (move, score) }
        }
        return best
    }

    /// Quantas rodadas simula antes de avaliar pela fama e pelo que a prateleira rende.
    static let horizon = 8

    mutating func finish(_ dice: inout PlayoutDice) -> Values {
        let last = table.round + Self.horizon
        while !table.isOver, table.round < last, let move = quickMove(&dice, noise: 0.5) { play(move, &dice) }
        var totals = Values(repeating: 0), values = Values(repeating: 0)
        for (seat, shop) in table.shops.enumerated() {
            totals[seat] = Float(shop.fame) - (table.isOver ? Float(shop.cards.count) * 0.01
                : -(Float(shop.yield.total) * 0.45 + Float(shop.goods.total) * 0.1))
        }
        for seat in table.shops.indices {
            var rival = -Float.infinity
            for other in table.shops.indices where other != seat { rival = max(rival, totals[other]) }
            let lead = totals[seat] - rival, soft = 1 / (1 + expf(-lead / 3.5))
            values[seat] = table.isOver ? 0.85 * (lead > 0 ? 1 : lead == 0 ? 0.5 : 0) + 0.15 * soft : soft
        }
        return values
    }
}

/// Três números seguidos, sem alocar memória.
private struct CollectionOfOneToThree: Sequence, IteratorProtocol {
    private let items: (Int, Int, Int)
    private var index = 0

    init(_ a: Int, _ b: Int, _ c: Int) { items = (a, b, c) }

    mutating func next() -> Int? {
        index += 1
        return index == 1 ? items.0 : index == 2 ? items.1 : index == 3 ? items.2 : nil
    }
}

/// Adversário do Empório. Só usa o que o lugar dele vê; montes e encomendas secretas ele imagina.
public struct EmporioComputer: ComputerPlayer {
    public typealias Rules = EmporioRules

    enum Skill {
        /// Escolhe pela estimativa, somando a cada jogada um acaso de até tantos pontos.
        case glance(noise: Float)
        case search(playouts: Int, trees: Int)

        static func of(_ level: ComputerLevel) -> Skill {
            switch level {
            case .iniciante: .glance(noise: 14)
            case .casual: .glance(noise: 3.5)
            case .intermediario: .search(playouts: 12, trees: 1)
            case .forte: .search(playouts: 150, trees: 1)
            case .mestre: .search(playouts: 2000, trees: 4)
            }
        }
    }

    public let level: ComputerLevel
    var skill: Skill
    var taste = EmporioTaste()

    public init(level: ComputerLevel) {
        self.level = level
        skill = .of(level)
    }

    public func chooseMove(from table: EmporioTable, seat: Seat, random: inout SeededGenerator) throws -> EmporioRules.Move {
        try Task.checkCancellation()
        let root = EmporioPosition(table: table, taste: taste)
        switch skill {
        case .glance(let noise):
            var dice = PlayoutDice(seed: random.next())
            return root.quickMove(&dice, noise: noise)!
        case let .search(playouts, trees):
            // A ordem em que as jogadas são geradas decide os empates.
            var order: [EmporioRules.Move: Int] = [:]
            root.forEachMove { move, _ in order[move] = order.count }
            let results = try PlayoutSearch.vote(
                root: root, settings: .init(playouts: playouts, width: 24), trees: trees, limit: .seconds(3), random: &random
            ) { order[$0]! < order[$1]! }
            return results[0].move
        }
    }
}
