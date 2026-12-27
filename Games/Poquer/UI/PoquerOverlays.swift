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
                    .fill(.black.opacity(0.22))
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
                        .strokeBorder(.primary.opacity(0.3), lineWidth: 1)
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
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .accessibilityElement(children: .combine)
    }

    private var rings: some View {
        ForEach(state.players.indices.filter { state.players[$0].won > 0 && state.players[$0].isShown }, id: \.self) { seat in
            RoundedRectangle(cornerRadius: layout.metrics.cornerRadius + 3, style: .continuous)
                .strokeBorder(Theme.done, lineWidth: 2.5)
                .placed(in: layout.hands[seat].insetBy(dx: -4, dy: -4))
        }
    }

    private func under(_ frame: CGRect) -> CGRect { CGRect(x: frame.midX - 75, y: frame.maxY + PoquerLayout.tagGap, width: 150, height: PoquerLayout.tagHeight) }

    /// Sob as cartas: a combinação de quem mostrou, ou o que a pessoa fez.
    private func tag(_ seat: Int) -> String? {
        if state.isOver, state.players[seat].isShown { return state.rank(seat)?.shortName }
        return state.deed(seat)
    }

    private func label(_ text: String, _ seat: Int) -> some View {
        let isWinner = state.isOver && state.players[seat].won > 0, isOut = state.players[seat].hasFolded
        return Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(isOut ? Theme.faintInk : Color(light: 0xF7F7F5, dark: 0xF7F7F5))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(isWinner ? Color(light: 0x2F7550, dark: 0x2F7550) : isOut ? Theme.cell : Theme.block, in: .capsule)
    }

    private func amounts(_ player: PoquerRules.Player, isIn: Bool, hasIcon: Bool) -> some View {
        HStack(spacing: 4) {
            Text(isIn || player.chips > 0 ? tally(player.chips) : "Fora").foregroundStyle(Theme.quietInk)
            if state.isOver, player.won > 0 {
                Text("+\(tally(player.won))").foregroundStyle(Theme.doneInk)
            } else if player.bet > 0, !state.isOver {
                HStack(spacing: 2) {
                    if hasIcon { Image(systemName: "circle.circle.fill").font(.system(size: 10)) }
                    Text(tally(player.bet))
                }
            }
        }
    }

    private func seatBadge(_ seat: Int) -> some View {
        let player = state.players[seat], isTurn = !state.isOver && state.turn == seat, isIn = !player.cards.isEmpty
        return VStack(spacing: 1) {
            HStack(spacing: 4) {
                if isTurn { Image(systemName: "play.fill").font(.system(size: 9)) }
                Text(state.name(seat)).font(.system(size: 12, weight: .semibold)).minimumScaleFactor(0.85)
                if state.button == seat, isIn {
                    Text("D")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(Theme.onBlock)
                        .frame(width: 15, height: 15)
                        .background(Theme.block, in: .circle)
                }
            }
            // Com cinco adversários e fichas de cinco dígitos, a aposta fica sem o desenho da ficha para o número caber.
            ViewThatFits(in: .horizontal) {
                amounts(player, isIn: isIn, hasIcon: true)
                amounts(player, isIn: isIn, hasIcon: false)
                amounts(player, isIn: isIn, hasIcon: false).font(.system(size: 10, weight: .medium))
            }
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
        }
        .foregroundStyle(isIn && !player.hasFolded ? Theme.ink : Theme.faintInk)
        .lineLimit(1)
        .minimumScaleFactor(0.92)
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(Theme.cell, in: .rect(cornerRadius: 10, style: .continuous))
        .overlay {
            if isTurn { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.selection, lineWidth: 2) }
        }
        .placed(in: layout.badges[seat], alignment: seat == 0 ? .trailing : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenBadge(seat, isIn: isIn))
    }

    private func spokenBadge(_ seat: Int, isIn: Bool) -> String {
        let player = state.players[seat]
        var parts = ["\(state.name(seat)): " + (isIn || player.chips > 0 ? chips(player.chips) : "fora da partida")]
        if state.button == seat, isIn { parts.append("com o botão") }
        if player.bet > 0, !state.isOver { parts.append("\(tally(player.bet)) à frente") }
        if let tag = tag(seat) { parts.append(tag) }
        return parts.joined(separator: ", ")
    }
}

extension View {
    /// Põe a view em um retângulo do espaço da mesa.
    func placed(in frame: CGRect, alignment: Alignment = .center) -> some View {
        self.frame(width: max(0, frame.width), height: max(0, frame.height), alignment: alignment)
            .offset(x: frame.minX, y: frame.minY)
    }
}
