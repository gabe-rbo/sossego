import CardCore
import CardUI
import CopasRules
import SuiteUI
import SwiftUI

/// Nomes, pontos, contornos e o cursor. Nada aqui recebe cliques.
struct CopasOverlays: View {
    let state: CopasRules.State
    let layout: CopasLayout
    /// Cartas escolhidas para passar, que a mesa mostra um pouco mais altas.
    let lifted: Set<Card>
    /// Cartas da mão que não podem sair agora.
    let blocked: Set<Card>
    let cursor: Int?

    private static let cursorColor = Color(light: 0xC2620A, dark: 0xF08C1E)

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: layout.metrics.cornerRadius, style: .continuous)
    }

    var body: some View {
        let handPoints = state.handPoints
        let received = state.received
        ZStack(alignment: .topLeading) {
            ForEach(layout.trick, id: \.play.card) { item in
                if item.play.seat == layout.trickWinner {
                    shape.strokeBorder(Theme.selection, lineWidth: 3).placed(in: item.frame)
                }
            }
            ForEach(Array(state.hands[0].enumerated()), id: \.element) { index, card in
                let isLast = index == state.hands[0].count - 1
                if blocked.contains(card) {
                    shape.fill(.black.opacity(0.2)).placed(in: layout.hand[index])
                        .mask(alignment: .topLeading) {
                            // Só a parte à vista escurece; a de baixo já está sob a carta vizinha.
                            Rectangle().placed(in: visiblePart(of: index, isLast: isLast))
                        }
                }
                if received.contains(card) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: max(12, layout.metrics.width * 0.2)))
                        .foregroundStyle(.white, Theme.selection)
                        .padding(4)
                        .placed(in: visiblePart(of: index, isLast: isLast), alignment: .bottomLeading)
                }
            }
            ForEach(0..<4, id: \.self) { badge($0, points: handPoints[$0]) }
            if state.phase != .play { scoreSheet.placed(in: layout.scoreSheet, alignment: state.phase == .over ? .bottom : .center) }
            if let cursor {
                shape.strokeBorder(Self.cursorColor, style: StrokeStyle(lineWidth: 3, dash: [5, 3]))
                    .placed(in: layout.hand[cursor].offsetBy(
                        dx: 0, dy: lifted.contains(state.hands[0][cursor]) ? -layout.metrics.height * 0.08 : 0))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func visiblePart(of index: Int, isLast: Bool) -> CGRect {
        var frame = layout.hand[index]
        if !isLast { frame.size.width = min(frame.width, layout.handStep) }
        return frame
    }

    private func badge(_ seat: Int, points handPoints: Int) -> some View {
        let isTurn = state.phase != .over && CopasRules.seatToMove(in: state)?.index == seat
        return VStack(spacing: 1) {
            HStack(spacing: 4) {
                if isTurn { Image(systemName: "play.fill").font(.system(size: 8)) }
                Text(CopasNames.seats[seat]).font(.system(size: 12, weight: .semibold))
            }
            HStack(spacing: 6) {
                Text(tally(state.scores[seat])).foregroundStyle(Theme.quietInk)
                if state.phase == .play, handPoints != 0 {
                    Label(handPoints > 0 ? "+\(handPoints)" : tally(handPoints), systemImage: "suit.heart.fill")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(handPoints > 0 ? Theme.errorInk : Theme.doneInk)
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
            if isTurn { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.selection, lineWidth: 2) }
        }
        .placed(in: layout.badges[seat], alignment: [.leading, .leading, .center, .trailing][seat])
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(CopasNames.seats[seat]): \(tally(state.scores[seat])) no placar, \(tally(handPoints)) nesta rodada, "
            + "\(quantity(state.hands[seat].count, "carta", "cartas"))")
    }

    /// O placar, entre uma rodada e outra e enquanto se escolhe o que passar.
    private var scoreSheet: some View {
        let last = state.phase == .over ? state.results.last : nil
        return Grid(horizontalSpacing: 18, verticalSpacing: 4) {
            ForEach(0..<4, id: \.self) { seat in
                GridRow {
                    Text(CopasNames.seats[seat]).gridColumnAlignment(.leading)
                    if let last {
                        Text(last.points[seat] > 0 ? "+\(last.points[seat])" : tally(last.points[seat]))
                            .foregroundStyle(Theme.quietInk)
                            .gridColumnAlignment(.trailing)
                    }
                    Text(tally(state.scores[seat])).bold().gridColumnAlignment(.trailing)
                }
                .fontWeight(state.leaders.contains(seat) ? .semibold : .regular)
            }
            Text("\(state.handNumber)ª rodada, até \(state.options.target.rawValue)")
                .font(.system(size: 11))
                .foregroundStyle(Theme.quietInk)
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .fixedSize()
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.cell, in: .rect(cornerRadius: 12, style: .continuous))
    }
}

extension View {
    /// Põe a view em um retângulo do espaço da mesa.
    func placed(in frame: CGRect, alignment: Alignment = .center) -> some View {
        self.frame(width: max(0, frame.width), height: max(0, frame.height), alignment: alignment)
            .offset(x: frame.minX, y: frame.minY)
    }
}
