import EmporioRules
import SuiteUI
import SwiftUI

/// Uma coisa da mesa que se aponta com o mouse ou o teclado.
enum EmporioSpot: Hashable {
    case pile(Int)
    case deck(Int)
    /// Do centro ou das próprias encomendas, pela carta.
    case card(Int)
}

/// "da banca", "do balcão", "da vitrine".
func ofTier(_ tier: Int) -> String {
    (tier == 1 ? "do " : "da ") + EmporioCard.tierNames[tier].lowercased()
}

/// O que a última jogada de um lugar fez, em uma frase, sozinha ou depois do nome de quem jogou.
func emporioAction(_ played: EmporioState.Played, startsSentence: Bool = true) -> String {
    var said = switch played.move {
    case let .take(goods, back):
        "Levou \(EmporioArt.list(goods))" + (back.total > 0 ? "; devolveu \(EmporioArt.list(back))" : "")
    case let .buy(card): "Comprou \(EmporioCard.all[card].name)"
    case let .order(card, _): "Encomendou \(EmporioCard.all[card].name)"
    case let .orderTop(tier, _): "Encomendou sem ver, \(ofTier(tier))"
    case .pass: "Passou a vez"
    }
    if !startsSentence { said = said.prefix(1).lowercased() + said.dropFirst() }
    said += "."
    if let guest = played.guest { said += " \(EmporioGuest.all[guest].name) chegou!" }
    return said
}

extension EmporioTable {
    /// As cartas que este lugar pode comprar agora.
    func affordable(_ id: Int, seat: Int = 0) -> Bool { shops[seat].price(of: EmporioCard.all[id]) != nil }

    /// Quanto falta de cada mercadoria, antes de usar vales.
    func missing(_ id: Int) -> Goods {
        let card = EmporioCard.all[id], shop = shops[0]
        var missing = Goods()
        for kind in 0..<Goods.kinds {
            missing[kind] = max(0, card.cost[kind] - shop.yield[kind] - shop.goods[kind])
        }
        return missing
    }

    /// Uma frase: o que se paga ou o que falta.
    func quote(_ id: Int) -> String {
        let card = EmporioCard.all[id], shop = shops[0]
        let discount = (0..<Goods.kinds).reduce(0) { $0 + min(card.cost[$1], shop.yield[$1]) }
        let off = discount > 0 ? " (desconto \(discount))" : ""
        if let price = shop.price(of: card) {
            return price.total == 0 ? "\(card.name): sai de graça\(off)." : "\(card.name): paga \(EmporioArt.list(price))\(off)."
        }
        let short = missing(id), vouchers = shop.goods[Goods.voucher]
        let need = short.total - vouchers
        return "\(card.name): falta \(EmporioArt.list(short))"
            + (vouchers > 0 ? "; seus vales cobrem \(vouchers), faltam \(need)" : "") + off + "."
    }
}

/// A mesa desenhada, sem a escolha de quem joga.
struct EmporioScene: View, Equatable {
    let table: EmporioTable
    let played: [EmporioState.Played?]
    let layout: EmporioLayout
    /// Mercadorias no caixa como ficam com a jogada que está sendo montada.
    let till: Goods
    /// Em uma sala, mudam quando alguém entra ou sai.
    let names: [String]

    var body: some View {
        Canvas { context, _ in
            layout.apply(to: &context)
            drawGuests(&context)
            drawMarket(&context)
            drawPiles(&context)
            drawMine(&context)
            for seat in 1..<table.shops.count { drawOpponent(&context, seat) }
        }
        .accessibilityHidden(true)
    }

    private func panel(_ context: inout GraphicsContext, _ r: CGRect, active: Bool = false) {
        let path = Path(roundedRect: r, cornerRadius: 8)
        context.fill(path, with: .color(EmporioArt.shelf))
        context.stroke(path, with: .color(active ? Theme.selection : EmporioArt.wood), lineWidth: active ? 2.5 : 1)
    }

    private func drawGuests(_ context: inout GraphicsContext) {
        for (i, id) in table.guests.enumerated() {
            let guest = EmporioGuest.all[id], r = layout.guest(i, of: table.guests.count)
            panel(&context, r)
            EmporioArt.text(&context, guest.name, size: 8.5, weight: .semibold, at: CGPoint(x: r.midX, y: r.minY + 8))
            let kinds = (0..<5).filter { guest.wants[$0] > 0 }
            let step = min(22, (r.width - 4) / CGFloat(kinds.count))
            for (k, kind) in kinds.enumerated() {
                let x = r.midX + (CGFloat(k) - CGFloat(kinds.count - 1) / 2) * step
                EmporioArt.good(&context, kind, center: CGPoint(x: x, y: r.minY + 22), size: 13)
                // Quanto você já tem na prateleira do que ele quer.
                let have = min(table.shops[0].yield[kind], guest.wants[kind])
                EmporioArt.text(&context, "\(have)/\(guest.wants[kind])", size: 8.5, weight: .bold,
                                color: have == guest.wants[kind] ? Theme.done : EmporioArt.ink,
                                at: CGPoint(x: x, y: r.minY + 34))
            }
        }
    }

    private func drawMarket(_ context: inout GraphicsContext) {
        for tier in 0..<3 {
            let r = layout.deck(tier)
            if table.deckCounts[tier] > 0 {
                EmporioArt.back(&context, tier: tier, in: r, label: "\(table.deckCounts[tier])")
            } else {
                context.stroke(Path(roundedRect: r, cornerRadius: 5), with: .color(EmporioArt.wood),
                               style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        for slot in 0..<12 {
            let r = layout.card(slot)
            if let id = table.market[slot] {
                EmporioArt.card(&context, EmporioCard.all[id], in: r, buyable: !table.isOver && table.affordable(id))
            } else {
                context.stroke(Path(roundedRect: r, cornerRadius: 6), with: .color(EmporioArt.wood),
                               style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
    }

    private func drawPiles(_ context: inout GraphicsContext) {
        for good in 0...5 {
            let r = layout.pile(good), count = table.stock[good]
            panel(&context, r)
            var layer = context
            layer.opacity = count == 0 ? 0.35 : 1
            EmporioArt.good(&layer, good, center: CGPoint(x: r.minX + r.width * 0.33, y: r.minY + 18), size: 24)
            EmporioArt.text(&layer, "\(count)", size: 17, weight: .bold,
                            at: CGPoint(x: r.minX + r.width * 0.73, y: r.minY + 18))
            EmporioArt.text(&layer, EmporioArt.words(good), size: 9, color: EmporioArt.soft,
                            at: CGPoint(x: r.midX, y: r.maxY - 8))
        }
    }

    private func drawMine(_ context: inout GraphicsContext) {
        let r = layout.mine, shop = table.shops[0]
        panel(&context, r, active: table.turn == 0 && !table.isOver)
        let x = r.minX + 36
        EmporioArt.text(&context, "Você", size: 11, weight: .bold, at: CGPoint(x: x, y: r.minY + 11))
        EmporioArt.text(&context, "\(shop.fame)", size: 27, weight: .bold, at: CGPoint(x: x, y: r.minY + 33))
        EmporioArt.text(&context, "de \(table.goal) de fama", size: 8.5, color: EmporioArt.soft,
                        at: CGPoint(x: x, y: r.minY + 50))
        EmporioArt.text(&context, "caixa \(till.total)/\(EmporioTable.limit)", size: 9.5, weight: .bold,
                        color: till.total > EmporioTable.limit ? Theme.error : EmporioArt.ink,
                        at: CGPoint(x: x, y: r.minY + 64))
        EmporioArt.text(&context, "\(shop.cards.count) \(shop.cards.count == 1 ? "produto" : "produtos")", size: 8.5,
                        color: EmporioArt.soft, at: CGPoint(x: x, y: r.minY + 76))
        for good in 0...5 {
            let box = layout.mineGood(good)
            EmporioArt.good(&context, good, center: CGPoint(x: box.midX, y: box.minY + 13), size: 20)
            EmporioArt.text(&context, "\(till[good])", size: 19, weight: .bold,
                            color: till[good] == 0 ? EmporioArt.soft : EmporioArt.ink,
                            at: CGPoint(x: box.midX, y: box.minY + 38))
            if good < 5 {
                let tag = CGRect(x: box.midX - 14, y: box.minY + 52, width: 28, height: 15)
                if shop.yield[good] > 0 {
                    context.fill(Path(roundedRect: tag, cornerRadius: 4), with: .color(EmporioArt.wood))
                }
                EmporioArt.text(&context, "+\(shop.yield[good])", size: 11, weight: .bold,
                                color: shop.yield[good] > 0 ? EmporioArt.ink : EmporioArt.soft,
                                at: CGPoint(x: tag.midX, y: tag.midY))
            }
        }
        for index in 0..<EmporioTable.maxOrders {
            let box = layout.order(index)
            if index < shop.orders.count, let id = shop.orders[index].card {
                EmporioArt.card(&context, EmporioCard.all[id], in: box, buyable: !table.isOver && table.affordable(id))
            } else {
                context.stroke(Path(roundedRect: box, cornerRadius: 6), with: .color(EmporioArt.woodDark),
                               style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                EmporioArt.text(&context, "encomenda", size: 9, color: EmporioArt.soft,
                                at: CGPoint(x: box.midX, y: box.midY))
            }
        }
    }

    private func drawOpponent(_ context: inout GraphicsContext, _ seat: Int) {
        let r = layout.opponent(seat), shop = table.shops[seat]
        panel(&context, r, active: table.turn == seat && !table.isOver)
        let name = context.fitted(names[seat], font: .system(size: 11, weight: .bold, design: .rounded), width: r.width - 82)
        EmporioArt.text(&context, name, size: 11, weight: .bold,
                        at: CGPoint(x: r.minX + 7, y: r.minY + 10), anchor: .leading)
        EmporioArt.text(&context, "\(shop.fame) de fama", size: 11, weight: .bold,
                        at: CGPoint(x: r.maxX - 7, y: r.minY + 10), anchor: .trailing)
        let step = (r.width - 8) / 6
        for good in 0...5 {
            let x = r.minX + 4 + (CGFloat(good) + 0.5) * step
            EmporioArt.good(&context, good, center: CGPoint(x: x, y: r.minY + 25), size: 12)
            EmporioArt.text(&context, "\(shop.goods[good])", size: 11, weight: .bold, at: CGPoint(x: x, y: r.minY + 38))
            if good < 5 {
                EmporioArt.text(&context, "+\(shop.yield[good])", size: 9.5, weight: .semibold,
                                color: shop.yield[good] > 0 ? EmporioArt.ink : EmporioArt.soft.opacity(0.6),
                                at: CGPoint(x: x, y: r.minY + 49))
            }
        }
        for index in 0..<EmporioTable.maxOrders {
            let box = CGRect(x: r.minX + 6 + CGFloat(index) * 30, y: r.minY + 57, width: 27, height: 24)
            guard index < shop.orders.count else {
                context.stroke(Path(roundedRect: box, cornerRadius: 4), with: .color(EmporioArt.wood),
                               style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                continue
            }
            let order = shop.orders[index]
            if let id = order.card {
                let card = EmporioCard.all[id]
                context.fill(Path(roundedRect: box, cornerRadius: 4), with: .color(EmporioArt.paper))
                context.stroke(Path(roundedRect: box, cornerRadius: 4), with: .color(EmporioArt.woodDark), lineWidth: 1)
                EmporioArt.good(&context, card.good, center: CGPoint(x: box.minX + 9, y: box.midY), size: 13)
                EmporioArt.text(&context, "\(card.fame)", size: 11, weight: .bold,
                                at: CGPoint(x: box.maxX - 7, y: box.midY))
            } else {
                EmporioArt.back(&context, tier: order.tier, in: box)
            }
        }
        // Produtos e fregueses.
        let count = "\(shop.cards.count) prod." + (shop.guests.isEmpty ? "" : " · \(shop.guests.count) freg.")
        EmporioArt.text(&context, count, size: 9, color: EmporioArt.soft,
                        at: CGPoint(x: r.maxX - 6, y: r.minY + 69), anchor: .trailing)
        if let last = played[seat] {
            let box = CGRect(x: r.minX + 6, y: r.minY + 84, width: r.width - 12, height: r.height - 86)
            context.draw(Text(emporioAction(last))
                .font(.system(size: 9.5, weight: last.guest == nil ? .regular : .bold))
                .foregroundStyle(EmporioArt.ink), in: box)
        }
    }
}
