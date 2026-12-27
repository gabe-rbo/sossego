import RincaoRules
import SuiteUI
import SwiftUI

/// A mão: cinco bens. Ao trocar, entregar ou escolher, cada um ganha seus botões.
struct GoodsPicker: View {
    enum Kind: Equatable {
        case idle
        case discard(Draft), trade(Draft), plenty(Draft)
        case broker
    }

    let view: RincaoRules.Observation
    let draft: Kind
    let change: (Good, Int) -> Void

    private var current: Draft? {
        switch draft {
        case .discard(let draft), .trade(let draft), .plenty(let draft): draft
        case .idle, .broker: nil
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Good.allCases, id: \.self) { good in
                column(good)
                    .padding(.vertical, 3)
                    .frame(minWidth: current == nil ? 34 : 56, maxWidth: current == nil ? 54 : 62)
                    .frame(height: 66)
                    .background {
                        if current?.column == good.rawValue {
                            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.selection.opacity(0.18))
                        }
                    }
                    .help(help(good))
            }
        }
    }

    @ViewBuilder private func column(_ good: Good) -> some View {
        let count = view.hand[good]
        if draft == .broker {
            Button { change(good, 1) } label: { icon(good, count, below: Text("\(good.rawValue + 1)").foregroundStyle(.secondary)) }
                .buttonStyle(.plain)
                .accessibilityLabel("Pedir \(good.name) a todos")
        } else if let current {
            VStack(spacing: 3) {
                HStack(spacing: 3) {
                    GoodIcon(good).equatable().frame(width: 24, height: 24)
                    Text("\(count)").font(.callout.weight(.semibold).monospacedDigit())
                }
                let delta = current.changes[good.rawValue]
                Text(delta == 0 ? "·" : delta < 0 ? "−\(-delta)" : "+\(delta)")
                    .font(.callout.weight(.bold).monospacedDigit())
                    .foregroundStyle(delta < 0 ? AnyShapeStyle(Theme.error) : delta > 0 ? AnyShapeStyle(Theme.done) : AnyShapeStyle(.tertiary))
                    .frame(height: 13)
                HStack(spacing: 4) {
                    if !isPlenty { sign("minus", "Dar \(good.name)", count + current.changes[good.rawValue] > 0) { change(good, -1) } }
                    sign("plus", isDiscard ? "Ficar com \(good.name)" : "Pedir \(good.name)", !isDiscard || delta < 0) { change(good, 1) }
                }
            }
        } else {
            icon(good, count, below: Text("\(view.table.rate(view.seat, good)):1")
                .foregroundStyle(view.table.rate(view.seat, good) < 4 ? AnyShapeStyle(Theme.done) : AnyShapeStyle(.tertiary)))
                .opacity(count == 0 ? 0.42 : 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(count) \(good.name)")
        }
    }

    private var isPlenty: Bool { if case .plenty = draft { true } else { false } }
    private var isDiscard: Bool { if case .discard = draft { true } else { false } }

    private func icon(_ good: Good, _ count: Int, below: some View) -> some View {
        VStack(spacing: 0) {
            GoodIcon(good).equatable().frame(width: 30, height: 30)
            Text("\(count)").font(.title3.weight(.bold).monospacedDigit()).contentTransition(.numericText())
            below.font(.system(size: 10, weight: .semibold))
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    private func sign(_ symbol: String, _ label: String, _ isEnabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
                .frame(width: 25, height: 21)
                .background(Theme.cell, in: .rect(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line) }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }

    private func help(_ good: Good) -> String {
        "\(good.name.capitalized): vem de \(good.land). O armazém dá 1 por \(view.table.rate(view.seat, good)) e tem \(view.table.bank[good])."
    }
}

/// Algo para construir, comprar ou abrir, com o preço.
struct ShelfButton: View {
    let number: Int
    let title: String
    let price: Goods?
    let left: Int?
    let isOn: Bool
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                HStack(spacing: 3) {
                    Text("\(number)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    Text(title).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 4)
                if let price { icons(price) } else {
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 15, weight: .semibold)).frame(height: 30)
                }
            }
            .frame(minWidth: 54, maxWidth: 72)
            .frame(height: 62)
            .background(Theme.cell, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(isOn ? Theme.selection : Theme.line, lineWidth: isOn ? 2.5 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .help(help)
        .accessibilityLabel(help)
    }

    private var help: String {
        guard let price else { return "Trocar com os vizinhos ou no armazém" }
        return "\(title): \(RincaoText.list(price))" + (left.map { ". Restam \($0)." } ?? "")
    }

    /// Até três por linha.
    private func icons(_ price: Goods) -> some View {
        let list = Good.allCases.flatMap { Array(repeating: $0, count: price[$0]) }
        let split = list.count > 3 ? (list.count + 1) / 2 : list.count
        return VStack(spacing: 1) {
            ForEach([Array(list.prefix(split)), Array(list.dropFirst(split))], id: \.self) { row in
                if !row.isEmpty {
                    HStack(spacing: 1) { ForEach(Array(row.enumerated()), id: \.offset) { GoodIcon($1).equatable().frame(width: 15, height: 15) } }
                }
            }
        }
        .frame(height: 30)
    }
}

/// As cartas na mão, em uma ou duas fileiras.
struct CardGrid: View {
    let view: RincaoRules.Observation
    let isLive: Bool
    let rows: Int
    let use: (Card) -> Void

    private static let keys: [Card: Int] = [.sieve: 6, .roadwork: 7, .plenty: 8, .broker: 9]

    var body: some View {
        let held = Card.allCases.filter { view.cards[$0] > 0 }
        LazyHGrid(rows: rows == 1 || held.count == 1 ? [GridItem(.fixed(30))] : [GridItem(.fixed(30), spacing: 3), GridItem(.fixed(30))], spacing: 4) {
            ForEach(held, id: \.self) { card in
                let canUse = isLive && view.canPlay(card)
                Button { use(card) } label: {
                    HStack(spacing: 3) {
                        Image(systemName: RincaoStyle.symbol(card)).font(.system(size: 13))
                        if view.cards[card] > 1 { Text("\(view.cards[card])").font(.caption.weight(.bold)) }
                    }
                    .foregroundStyle(RincaoStyle.ink)
                    .frame(width: 38, height: 30)
                    .background(RincaoStyle.paper, in: .rect(cornerRadius: 7))
                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(canUse ? Theme.selection : Theme.line, lineWidth: canUse ? 2 : 1) }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(!canUse)
                .opacity(canUse || card == .feast ? 1 : 0.6)
                .help("\(card.name). \(card.note)" + note(card))
                .accessibilityLabel("\(card.name). \(card.note)" + note(card))
            }
        }
        .frame(height: rows == 1 ? 32 : 63)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func note(_ card: Card) -> String {
        if card != .feast, view.cards[card] == view.fresh[card] { return " Só na próxima vez." }
        return Self.keys[card].map { " (\($0))" } ?? ""
    }
}

/// Um vizinho que topou ou respondeu com outros termos.
struct PartnerButton: View {
    let number: Int
    let seat: Int
    let terms: Offer
    let isSame: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                HStack(spacing: 5) {
                    Text("\(number)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    PlayerBadge(seat: seat)
                    Text(RincaoText.name(seat)).font(.callout.weight(.semibold))
                }
                HStack(spacing: 5) {
                    GoodsRow(goods: terms.give, size: 16)
                    Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold))
                    GoodsRow(goods: terms.take, size: 16)
                }
                Text(isSame ? "topa" : "outra proposta").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 62)
            .background(Theme.cell, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.selection, lineWidth: 1.5) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(RincaoText.name(seat)): dar \(RincaoText.list(terms.give)) por \(RincaoText.list(terms.take))")
    }
}
