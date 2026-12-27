import CardCore
import CardUI
import MauMauRules
import SuiteUI
import SwiftUI

/// Nomes, contas, o naipe pedido e o cursor. Nada aqui recebe cliques.
struct MauMauOverlays: View {
    let state: MauMauRules.State
    let layout: MauMauLayout
    /// A carta à espera do naipe, que a mesa mostra um pouco mais alta.
    let lifted: Card?
    let blocked: Set<Card>
    let cursor: Int?

    private static let cursorColor = Color(light: 0xC2620A, dark: 0xF08C1E)

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: layout.metrics.cornerRadius, style: .continuous)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(layout.hand, id: \.card) { item in
                if blocked.contains(item.card) {
                    shape.fill(.black.opacity(0.22)).placed(in: item.frame)
                        // Só a parte à vista escurece; a de baixo já está sob a carta vizinha.
                        .mask(alignment: .topLeading) { Rectangle().placed(in: item.visible) }
                }
                if state.hasDrawn, state.turn == 0, item.card == state.hands[0].last {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: max(12, layout.metrics.width * 0.2)))
                        .foregroundStyle(.white, Theme.selection)
                        .padding(4)
                        .placed(in: item.visible, alignment: .bottomLeading)
                }
            }
            ForEach(0..<state.seatCount, id: \.self) { seatBadge($0) }
            if state.phase == .play { center }
            if let cursor {
                let item = layout.hand[cursor]
                shape.strokeBorder(Self.cursorColor, style: StrokeStyle(lineWidth: 3, dash: [5, 3]))
                    .placed(in: item.frame.offsetBy(dx: 0, dy: item.card == lifted ? -layout.metrics.height * 0.08 : 0))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    @ViewBuilder private var center: some View {
        let (stock, pile) = (layout.stock, layout.pile)
        Text("\(state.stock.count) no monte")
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Color.onFelt)
            .fixedSize()
            .placed(in: CGRect(x: stock.minX, y: stock.maxY + 2, width: stock.width, height: 16))
        if state.pending > 0 {
            Text("+\(state.pending)")
                .font(.system(size: layout.metrics.width * 0.34, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.onBlock)
                .padding(.horizontal, 8)
                .background(Theme.block, in: .capsule)
                .placed(in: stock)
        }
        if state.top.choosesSuit {
            HStack(spacing: 4) {
                Image(systemName: state.suit.symbolName).foregroundStyle(suitColor(state.suit))
                Text(state.suit.name).foregroundStyle(Theme.ink)
            }
            .font(.system(size: 14, weight: .semibold))
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Theme.cell, in: .capsule)
            .placed(in: CGRect(x: pile.maxX + 8, y: pile.minY, width: 90, height: pile.height), alignment: .leading)
        }
        // A seta mostra para que lado a vez anda; entre dois, tanto faz.
        if state.aliveCount > 2 {
            Image(systemName: state.direction > 0 ? "arrow.clockwise" : "arrow.counterclockwise")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Color.onFelt)
                .placed(in: CGRect(x: stock.minX - 44, y: stock.minY, width: 32, height: stock.height))
        }
    }

    private func suitColor(_ suit: Suit) -> Color { suit.isRed ? Theme.error : Theme.ink }

    private func seatBadge(_ seat: Int) -> some View {
        let isTurn = state.phase == .play && state.turn == seat, isAlive = state.isAlive(seat)
        let isWinner = state.phase == .over && state.result?.winner == seat
        let cost = state.phase == .over ? state.result?.costs[seat] ?? 0 : 0, count = state.hands[seat].count
        let hasPoints = state.options.length != .oneRound
        return VStack(spacing: 1) {
            HStack(spacing: 4) {
                if isTurn { Image(systemName: "play.fill").font(.system(size: 9)) }
                if isWinner { Image(systemName: "crown.fill").font(.system(size: 10)) }
                Text(state.name(seat)).font(.system(size: 12, weight: .semibold)).minimumScaleFactor(0.85)
            }
            HStack(spacing: 6) {
                if state.phase == .play, isAlive {
                    Label("\(count)", systemImage: "rectangle.portrait.on.rectangle.portrait")
                        .foregroundStyle(count == 1 ? Theme.error : Theme.ink)
                }
                if hasPoints { Text(isAlive ? "\(state.points[seat]) pts" : "Fora").foregroundStyle(Theme.faintInk) }
                if cost > 0 { Text("−\(cost)").foregroundStyle(Theme.error) }
            }
            .labelStyle(CompactLabel())
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
        }
        .foregroundStyle(isAlive ? Theme.ink : Theme.faintInk)
        .lineLimit(1)
        .minimumScaleFactor(0.92)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Theme.cell, in: .rect(cornerRadius: 10, style: .continuous))
        .overlay {
            if isTurn || isWinner {
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.selection, lineWidth: 2)
            }
        }
        .placed(in: layout.badges[seat], alignment: seat == 0 ? .leading : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(state.name(seat)): \(quantity(count, "carta", "cartas"))"
            + (hasPoints ? ", \(isAlive ? quantity(state.points[seat], "ponto", "pontos") : "fora da partida")" : ""))
    }
}

private struct CompactLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.system(size: 10))
            configuration.title
        }
    }
}

extension Color {
    /// Texto secundário direto no pano, que é mais escuro que uma casa: `faintInk` não teria contraste ali.
    static let onFelt = Color(light: 0x465058, dark: 0xB4BCC4)
}

extension View {
    /// Põe a view em um retângulo do espaço da mesa.
    func placed(in frame: CGRect, alignment: Alignment = .center) -> some View {
        self.frame(width: max(0, frame.width), height: max(0, frame.height), alignment: alignment)
            .offset(x: frame.minX, y: frame.minY)
    }
}
