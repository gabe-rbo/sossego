@testable import EmporioRules
import PlayoutKit
import SuiteCore
import SuiteTestSupport
import Testing

/// Todas as jogadas que o computador considera, mais algumas que só uma pessoa faria.
private func moves(_ state: EmporioState) -> [EmporioRules.Move] {
    var all: [EmporioRules.Move] = []
    EmporioPosition(table: state.table, taste: .init()).forEachMove { move, _ in all.append(move) }
    for kind in 0..<Goods.kinds {
        let one = EmporioRules.Move.take(Goods(kinds: [kind]), returning: Goods())
        if state.canPlay(one) { all.append(one) }
    }
    return all
}

@Suite struct RulesTests {
    @Test func cardsAreBalanced() {
        #expect(EmporioCard.all.count == 80 && EmporioCard.all.enumerated().allSatisfy { $0.offset == $0.element.id })
        #expect(Set(EmporioCard.all.map(\.name)).count == 80)
        for good in 0..<Goods.kinds {
            let cards = EmporioCard.all.filter { $0.good == good }
            #expect((0..<3).map { tier in cards.count { $0.tier == tier } } == [7, 5, 4])
            #expect(cards.reduce(0) { $0 + $1.fame } == 29)
            // Cada mercadoria é pedida tanto quanto as outras.
            #expect(EmporioCard.all.reduce(0) { $0 + $1.cost[good] } == EmporioCard.all.reduce(0) { $0 + $1.cost[0] })
            #expect(EmporioGuest.all.reduce(0) { $0 + $1.wants[good] } == 15)
        }
    }

    @Test func followsTheContract() throws {
        for seed in 0..<12 as Range<UInt64> {
            let players = 2 + Int(seed % 3), options = EmporioRules.Options(players: players, goal: EmporioRules.goals[Int(seed % 3)])
            let each = [4, 5, 7][players - 2]
            try checkRules(
                EmporioRules.self, options: options, seed: seed, maxMoves: 500,
                choose: { state, random in random.element(of: moves(state)) },
                invariant: { state in
                    let table = state.table
                    // As mercadorias só mudam de mão.
                    for kind in 0...5 {
                        let held = table.shops.reduce(0) { $0 + $1.goods[kind] }
                        #expect(held + table.stock[kind] == (kind == 5 ? EmporioTable.vouchers : each))
                    }
                    #expect(table.shops.allSatisfy { $0.goods.total <= EmporioTable.limit && $0.orders.count <= 3 })
                    // Cada carta está em um lugar só.
                    let placed = table.market.compactMap { $0 } + table.shops.flatMap { $0.cards + $0.orders.compactMap(\.card) }
                    #expect(Set(placed).count == placed.count)
                    #expect(placed.count + state.deckSizes.reduce(0, +) == 80 && state.deckSizes == table.deckCounts)
                    for shop in table.shops {
                        #expect(shop.yield.total == shop.cards.count)
                        #expect(shop.fame == shop.cards.reduce(0) { $0 + EmporioCard.all[$1].fame } + 3 * shop.guests.count)
                    }
                })
        }
        #expect(throws: EmporioRules.InvalidOptions.self) { try EmporioRules.newGame(options: .init(goal: 13), seed: 1) }
    }

    @Test func takingGoods() throws {
        let state = try EmporioRules.newGame(options: .init(), seed: 3)
        func take(_ counts: [Int], back: [Int] = []) -> EmporioRules.Move { .take(Goods(counts), returning: Goods(back)) }
        #expect(state.canPlay(take([1, 1, 1])) && state.canPlay(take([1])) && state.canPlay(take([0, 0, 2])))
        #expect(!state.canPlay(take([1, 1, 1, 1])) && !state.canPlay(take([2, 1])) && !state.canPlay(take([3])))
        #expect(!state.canPlay(take([])) && !state.canPlay(take([0, 0, 0, 0, 0, 1])))
        // Devolver sem precisar não vale.
        #expect(!state.canPlay(take([1, 1, 1], back: [1])))
        // Com dois jogadores há quatro de cada: depois de uma, não dá mais para levar duas iguais.
        let next = try #require(EmporioRules.applying(take([1, 1, 1]), to: state))
        #expect(!next.canPlay(take([2])) && next.canPlay(take([0, 0, 0, 2])))
        #expect(next.table.turn == 1 && !next.canPlay(.pass))
    }

    @Test func tenGoodsAtMost() throws {
        var state = try EmporioRules.newGame(options: .init(players: 4), seed: 3)
        let empty = Goods()
        for goods in [[1, 1, 1], [0, 0, 1, 1, 1], [1, 1, 0, 1]] {
            state = try #require(EmporioRules.applying(.take(Goods(goods), returning: empty), to: state))
            // Os outros levam uma só, da pilha mais alta.
            for _ in 1..<4 {
                let kind = (0..<5).max { state.table.stock[$0] < state.table.stock[$1] }!
                state = try #require(EmporioRules.applying(.take(Goods(kinds: [kind]), returning: empty), to: state))
            }
        }
        #expect(state.table.shops[0].goods.total == 9)
        let kinds = (0..<5).filter { state.table.stock[$0] > 0 }
        let pick = Goods(kinds: kinds.prefix(2))
        #expect(state.table.excess(adding: pick) == 1)
        #expect(!state.canPlay(.take(pick, returning: empty)))
        let next = try #require(EmporioRules.applying(.take(pick, returning: Goods([1])), to: state))
        #expect(next.table.shops[0].goods.total == 10)
    }

    @Test func buyingUsesTheShelfThenVouchers() {
        var shop = EmporioShop()
        shop.goods = Goods([0, 2, 0, 0, 0, 1])
        shop.yield = Goods([1, 0, 1])
        // Café já rende; do mel falta um, que o vale cobre.
        let card = EmporioCard(id: 0, tier: 0, good: 0, fame: 0, cost: Goods([1, 1, 2]), name: "")
        #expect(shop.price(of: card) == Goods([0, 1, 0, 0, 0, 1]))
        let dear = EmporioCard(id: 0, tier: 0, good: 0, fame: 0, cost: Goods([1, 1, 3]), name: "")
        #expect(shop.price(of: dear) == nil)
    }

    @Test func secretOrdersStaySecret() throws {
        let state = try EmporioRules.newGame(options: .init(), seed: 5)
        let move = EmporioRules.Move.orderTop(2, returning: Goods())
        let next = try #require(EmporioRules.applying(move, to: state))
        #expect(EmporioRules.reveals(move, from: state, to: next))
        #expect(next.table.shops[0].goods[Goods.voucher] == 1)
        let mine = EmporioRules.observation(of: next, for: Seat(0)).shops[0].orders[0]
        let theirs = EmporioRules.observation(of: next, for: Seat(1)).shops[0].orders[0]
        #expect(mine.card != nil && theirs.card == nil && theirs.tier == 2 && theirs.isSecret)
        // Quem tem a encomenda compra dela, e ninguém mais.
        #expect(!next.canPlay(.buy(mine.card!)))
    }
    /// Comprar uma encomenda secreta mostra a carta aos outros, mesmo sem mexer nos montes.
    @Test func buyingASecretOrderRevealsIt() throws {
        var found = 0
        for seed in 0..<12 as Range<UInt64> {
            var state = try EmporioRules.newGame(options: .init(), seed: seed)
            state = try #require(EmporioRules.applying(.orderTop(0, returning: Goods()), to: state))
            let secret = try #require(state.table.shops[0].orders[0].card)
            var random = SeededGenerator(seed: seed)
            for _ in 0..<60 where !state.isOver {
                let buy = EmporioRules.Move.buy(secret)
                if state.table.turn == 0, state.canPlay(buy) {
                    let next = try #require(EmporioRules.applying(buy, to: state))
                    #expect(next.table.deckCounts == state.table.deckCounts)
                    #expect(EmporioRules.reveals(buy, from: state, to: next))
                    found += 1
                    break
                }
                // Só leva mercadorias, para os montes não mudarem.
                let takes = moves(state).filter { if case .take = $0 { true } else { false } }
                guard let move = random.element(of: takes) else { break }
                state = try #require(EmporioRules.applying(move, to: state))
            }
        }
        #expect(found > 0)
    }
}
