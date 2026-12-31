import BuracoRules
import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// Todos os jogos da mesa com as cartas grandes e à vista, o curinga marcado e os pontos de cada um.
struct BuracoMeldsSheet: View {
    let state: BuracoRules.State
    /// O lado que aparece primeiro.
    let first: Int
    let size: CGSize
    let close: () -> Void

    private var names: BuracoNames { BuracoNames(state.options) }
    private var width: CGFloat { min(600, size.width - 16) }
    private var metrics: CardMetrics { CardMetrics(width: min(58, width / 10)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Jogos na mesa").font(.headline)
                Spacer(minLength: 12)
                Button("Fechar", action: close).buttonStyle(.glass).help("Fechar (Esc)")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    section(first)
                    section(1 - first)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fadesCutLines()
            .frame(maxHeight: max(120, size.height - 84))
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: width)
        // A sombra é do fundo: na janela inteira, ela apareceria também atrás dos textos e das cartas.
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.cell)
                .shadow(color: .black.opacity(0.25), radius: 14, y: 5)
        }
    }

    private func section(_ team: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(names.melds(of: team)).font(.system(size: 14, weight: .bold)).accessibilityAddTraits(.isHeader)
            if state.melds[team].isEmpty {
                Text("Nenhum jogo baixado.").font(.system(size: 12)).foregroundStyle(Theme.quietInk)
            }
            ForEach(state.melds[team].indices, id: \.self) { row(state.melds[team][$0]) }
        }
    }

    private func row(_ meld: Meld) -> some View {
        let badge = meld.badge(state.options)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(meld.title).font(.system(size: 12, weight: .semibold))
                if let badge { Pill(text: "\(badge.text) · \(meld.cards.count)", symbol: badge.symbol, size: 11) }
                Spacer(minLength: 8)
                Text(points(meld)).font(.system(size: 12).monospacedDigit())
            }
            .lineLimit(1)
            cards(meld)
            if let sentence = meld.wildSentence {
                Text("\(meld.wildLabel ?? ""): \(sentence)").font(.system(size: 12)).foregroundStyle(Theme.quietInk)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(meld.spokenDescription(state.options)), \(points(meld)) pontos")
    }

    private func points(_ meld: Meld) -> String {
        let (cards, bonus) = (state.options.points(meld.cards), meld.bonus(state.options))
        return bonus == 0 ? tally(cards) : "\(tally(cards)) + \(tally(bonus)) = \(tally(cards + bonus))"
    }

    private func cards(_ meld: Meld) -> some View {
        let last = CGFloat(max(1, meld.cards.count - 1))
        let step = min(metrics.width * 0.66, (width - 32 - metrics.width) / last)
        return ZStack(alignment: .topLeading) {
            ForEach(meld.cards.indices, id: \.self) { index in
                let card = meld.cards[index]
                CardView(card, isFaceUp: true, metrics: metrics)
                    .offset(x: CGFloat(index) * step)
                if card == meld.wild {
                    WildRing(radius: metrics.cornerRadius)
                        .placed(in: CGRect(
                            x: CGFloat(index) * step, y: 0, width: index == meld.cards.count - 1 ? metrics.width : step,
                            height: metrics.height))
                }
            }
        }
        .frame(width: step * CGFloat(meld.cards.count - 1) + metrics.width, height: metrics.height, alignment: .topLeading)
    }
}
