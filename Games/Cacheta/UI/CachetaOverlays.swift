import CachetaRules
import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// Nomes, pontos, marcas dos curingas e o cursor. Nada aqui recebe cliques.
struct CachetaOverlays: View {
    let state: CachetaRules.State
    let layout: CachetaLayout
    /// A carta escolhida, que a mesa mostra um pouco mais alta.
    let lifted: Card?
    let cursor: Int?

    private static let cursorColor = Color(light: 0xC2620A, dark: 0xF08C1E)

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: layout.metrics.cornerRadius, style: .continuous)
    }
    private var tagSize: CGFloat { max(9, min(18, layout.metrics.width * 0.14)) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(layout.hand.enumerated()), id: \.element.card) { index, item in mark(item.card, index: index) }
            ForEach(0..<state.seatCount, id: \.self) { seatBadge($0) }
            if layout.vira != .zero { piles }
            ForEach(Array(layout.wilds.enumerated()), id: \.offset) { _, frame in
                Image(systemName: "star.circle.fill")
                    .font(.system(size: max(12, layout.metrics.width * 0.2)))
                    .foregroundStyle(Theme.onBlock, Theme.block)
                    .padding(4)
                    .placed(in: frame, alignment: .bottomLeading)
            }
            if let spare = layout.spare { caption("Sobrou", under: spare) }
            if let cursor {
                shape.strokeBorder(Self.cursorColor, style: StrokeStyle(lineWidth: 3, dash: [5, 3]))
                    .placed(in: layout.hand[cursor].frame.offsetBy(dx: 0, dy: lift(layout.hand[cursor].card)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func lift(_ card: Card) -> CGFloat { card == lifted ? -layout.metrics.height * 0.08 : 0 }

    @ViewBuilder private func mark(_ card: Card, index: Int) -> some View {
        let isLast = index == layout.hand.count - 1
        let frame = layout.hand[index].frame.offsetBy(dx: 0, dy: lift(card))
        let visible = CGRect(x: frame.minX, y: frame.minY, width: isLast ? frame.width : min(frame.width, layout.handStep), height: frame.height)
        if state.isWild(card) {
            Text("Curinga")
                .font(.system(size: tagSize, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.onBlock)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(Theme.block, in: .capsule)
                .padding(3)
                .placed(in: visible, alignment: .bottomLeading)
        } else if card == state.drawn {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: max(12, layout.metrics.width * 0.2)))
                .foregroundStyle(.white, Theme.selection)
                .padding(4)
                .placed(in: visible, alignment: .bottomLeading)
        }
    }

    private var piles: some View {
        ZStack(alignment: .topLeading) {
            caption(wildCaption, under: layout.vira)
            caption("\(state.stock.count) no monte", under: layout.stock)
        }
    }

    /// "Curinga 9♣ 9♠", ou só "Curinga 9" quando vale todo naipe.
    private var wildCaption: String {
        let wilds = [Card].decks().filter { state.options.isWild($0, vira: state.vira) }
        if [.anySuit, .deuces].contains(state.options.wild) { return "Curinga \(wilds[0].rank!.symbol)" }
        return wilds.isEmpty ? "Vira" : "Curinga " + wilds.map(\.description).joined(separator: " ")
    }

    private func caption(_ text: String, under frame: CGRect) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.quietInk)
            .lineLimit(1)
            .fixedSize()
            .placed(in: CGRect(x: frame.minX, y: frame.maxY + 3, width: frame.width, height: 15))
    }

    private func seatBadge(_ seat: Int) -> some View {
        let isTurn = state.phase != .over && CachetaRules.seatToMove(in: state)?.index == seat
        let isAlive = state.isAlive(seat), isWinner = state.phase == .over && state.result?.winner == seat
        let side = CachetaNames.side(seat, players: state.seatCount)
        return VStack(spacing: 1) {
            HStack(spacing: 4) {
                if isTurn { Image(systemName: "play.fill").font(.system(size: 8)) }
                if isWinner { Image(systemName: "crown.fill").font(.system(size: 9)) }
                Text(state.names.seat(seat)).font(.system(size: 12, weight: .semibold))
            }
            HStack(spacing: 6) {
                Text(isAlive ? points(state.lives[seat]) : "Fora").foregroundStyle(Theme.quietInk)
                if state.ran[seat] {
                    Text("Correu").foregroundStyle(Theme.errorInk)
                } else if state.phase == .over, let result = state.result, result.cost > 0, !isWinner, !state.hands[seat].isEmpty {
                    Text("−\(result.cost)").foregroundStyle(Theme.errorInk)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .monospacedDigit()
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .background(Theme.cell.opacity(isTurn ? 1 : 0.55), in: .rect(cornerRadius: 10, style: .continuous))
        .overlay {
            if isTurn || isWinner {
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.selection, lineWidth: 2)
            }
        }
        .available(isAlive)
        .placed(in: layout.badges[seat], alignment: [.leading, .leading, .center, .trailing][side])
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(state.names.seat(seat)): \(isAlive ? points(state.lives[seat]) : "fora da partida"), "
            + (state.ran[seat] ? "correu, " : "")
            + "\(quantity(state.hands[seat].count, "carta", "cartas"))")
    }
}

extension View {
    /// Põe a view em um retângulo do espaço da mesa.
    func placed(in frame: CGRect, alignment: Alignment = .center) -> some View {
        self.frame(width: max(0, frame.width), height: max(0, frame.height), alignment: alignment)
            .offset(x: frame.minX, y: frame.minY)
    }
}
