import CardUI
import PoquerRules
import SuiteUI
import SwiftUI

/// Fichas, apostas, botão e combinações. Nada aqui recebe cliques.
struct PoquerOverlays: View {
    let state: PoquerRules.State
    let layout: PoquerLayout

    var body: some View {
        ZStack(alignment: .topLeading) {
            pot.placed(in: layout.pot)
            if state.isOver { rings }
            if state.players[0].hasFolded {
                RoundedRectangle(cornerRadius: layout.metrics.cornerRadius, style: .continuous)
                    .fill(Theme.felt.opacity(0.55))
                    .placed(in: layout.hands[0])
            }
            ForEach(0..<state.seatCount, id: \.self) { seat in
                seatBadge(seat)
                if let text = tag(seat) { label(text, seat).placed(in: under(layout.hands[seat])) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// Os lugares das cartas que ainda não viraram ficam atrás delas.
    struct Slots: View {
        let layout: PoquerLayout
        let count: Int

        var body: some View {
            ZStack(alignment: .topLeading) {
                ForEach(count..<5, id: \.self) { index in
                    RoundedRectangle(cornerRadius: layout.metrics.cornerRadius, style: .continuous)
                        .strokeBorder(.primary.opacity(0.14), lineWidth: 1)
                        .placed(in: layout.board[index])
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
        }
    }

    private var pot: some View {
        let amounts = state.isOver ? state.awards.map(\.amount) : state.pots.map(\.amount)
        // Os paralelos só se separam depois que alguém pôs tudo.
        let isSplit = amounts.count > 1 && (state.isOver || state.players.contains(where: \.isAllIn))
        return HStack(spacing: 6) {
            Image(systemName: "circle.circle.fill").font(.system(size: 12))
            Text(isSplit ? "Potes " + amounts.map(tally).joined(separator: " + ") : "Pote \(tally(amounts.reduce(0, +)))")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    private var rings: some View {
        ForEach(state.players.indices.filter { state.players[$0].won > 0 && state.players[$0].isShown }, id: \.self) { seat in
            RoundedRectangle(cornerRadius: layout.metrics.cornerRadius + 3, style: .continuous)
                .strokeBorder(Theme.done, lineWidth: 2.5)
                .placed(in: layout.hands[seat].insetBy(dx: -4, dy: -4))
        }
    }

    private func under(_ frame: CGRect) -> CGRect { CGRect(x: frame.midX - 75, y: frame.maxY - 9, width: 150, height: 20) }

    /// Sob as cartas: a combinação de quem mostrou, ou o que a pessoa fez.
    private func tag(_ seat: Int) -> String? {
        if state.isOver, state.players[seat].isShown { return state.rank(seat)?.shortName }
        return state.deed(seat)
    }

    private func label(_ text: String, _ seat: Int) -> some View {
        let isWinner = state.isOver && state.players[seat].won > 0
        return Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Theme.onBlock)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(isWinner ? Color(light: 0x2F7550, dark: 0x2F7550) : Theme.block, in: .capsule)
            .opacity(state.players[seat].hasFolded ? 0.6 : 1)
    }

    private func seatBadge(_ seat: Int) -> some View {
        let player = state.players[seat], isTurn = !state.isOver && state.turn == seat, isIn = !player.cards.isEmpty
        return VStack(spacing: 1) {
            HStack(spacing: 4) {
                if isTurn { Image(systemName: "play.fill").font(.system(size: 8)) }
                Text(state.name(seat)).font(.system(size: 12, weight: .semibold))
                if state.button == seat, isIn {
                    Text("D")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(Theme.onBlock)
                        .frame(width: 14, height: 14)
                        .background(Theme.block, in: .circle)
                }
            }
            HStack(spacing: 6) {
                Text(isIn || player.chips > 0 ? tally(player.chips) : "Fora").foregroundStyle(.secondary)
                if state.isOver, player.won > 0 {
                    Text("+\(tally(player.won))").foregroundStyle(Theme.done)
                } else if player.bet > 0, !state.isOver {
                    HStack(spacing: 2) {
                        Image(systemName: "circle.circle.fill").font(.system(size: 9))
                        Text(tally(player.bet))
                    }
                }
            }
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .background(Theme.cell.opacity(isTurn ? 1 : 0.55), in: .rect(cornerRadius: 10, style: .continuous))
        .overlay {
            if isTurn { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.selection, lineWidth: 2) }
        }
        .opacity(isIn && !player.hasFolded ? 1 : 0.6)
        .placed(in: layout.badges[seat], alignment: seat == 0 ? .leading : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(state.name(seat)): \(isIn || player.chips > 0 ? chips(player.chips) : "fora da partida")"
            + (state.button == seat && isIn ? ", com o botão" : "")
            + (player.bet > 0 && !state.isOver ? ", \(tally(player.bet)) à frente" : "")
            + (tag(seat).map { ", " + $0 } ?? ""))
    }
}

extension View {
    /// Põe a view em um retângulo do espaço da mesa.
    func placed(in frame: CGRect, alignment: Alignment = .center) -> some View {
        self.frame(width: max(0, frame.width), height: max(0, frame.height), alignment: alignment)
            .offset(x: frame.minX, y: frame.minY)
    }
}
