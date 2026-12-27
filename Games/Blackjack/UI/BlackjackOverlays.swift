import BlackjackRules
import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// Totais, fichas, apostas e resultados. Nada aqui recebe cliques.
struct BlackjackOverlays: View {
    let state: BlackjackRules.State
    let layout: BlackjackLayout

    var body: some View {
        ZStack(alignment: .topLeading) {
            if state.players[0].hands.isEmpty, state.phase == .bet { emptyPlace }
            ForEach(layout.spots, id: \.key) { spot in
                let hand = state.players[spot.seat].hands[spot.index]
                if state.phase == .play, state.turn == spot.seat, state.handIndex == spot.index {
                    RoundedRectangle(cornerRadius: layout.metrics.cornerRadius + 3, style: .continuous)
                        .strokeBorder(Theme.selection, lineWidth: 2.5)
                        .placed(in: spot.frame.insetBy(dx: -4, dy: -4))
                }
                tag(text(hand), color: color(hand)).placed(in: under(spot.frame))
            }
            if !state.dealer.isEmpty {
                tag(state.isHoleHidden ? "Banca" : "Banca \(state.phase == .over ? "\(HandValue(state.dealer).total)" : HandValue(state.dealer).text)", color: Theme.block)
                    .placed(in: under(layout.dealer))
            }
            ForEach(0..<state.seatCount, id: \.self) { seatBadge($0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private var emptyPlace: some View {
        RoundedRectangle(cornerRadius: layout.metrics.cornerRadius, style: .continuous)
            .strokeBorder(.primary.opacity(0.16), lineWidth: 1)
            .placed(in: CGRect(
                x: layout.status.midX - layout.metrics.width / 2, y: layout.badges[0].midY - layout.metrics.height / 2,
                width: layout.metrics.width, height: layout.metrics.height))
    }

    /// Uma faixa na beira de baixo das cartas.
    private func under(_ frame: CGRect) -> CGRect { CGRect(x: frame.midX - 70, y: frame.maxY - 9, width: 140, height: 20) }

    private func tag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Theme.onBlock)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(color, in: .capsule)
    }

    private func text(_ hand: BlackjackRules.Hand) -> String {
        switch hand.outcome {
        case .blackjack: "Blackjack!"
        case .win: "\(hand.value.total) ganhou"
        case .push: "\(hand.value.total) empatou"
        case .loss: "\(hand.value.total) perdeu"
        case .bust: "\(hand.value.total) estourou"
        case .surrender: "Desistiu"
        case nil: hand.isNatural ? "Blackjack!" : hand.value.isBust ? "\(hand.value.total) estourou"
            : hand.value.text + (hand.isDoubled ? " ×2" : "")
        }
    }

    private func color(_ hand: BlackjackRules.Hand) -> Color {
        switch hand.outcome {
        case .blackjack, .win: Color(light: 0x2F7550, dark: 0x2F7550)
        case .loss, .bust: Color(light: 0xA63A31, dark: 0xA63A31)
        default: hand.value.isBust ? Color(light: 0xA63A31, dark: 0xA63A31) : Theme.block
        }
    }

    private func seatBadge(_ seat: Int) -> some View {
        let player = state.players[seat]
        let isTurn = state.phase != .over && state.turn == seat, isAlive = state.isAlive(seat) || !player.hands.isEmpty
        let isLeader = isAlive && state.leaders.count < state.seatCount && state.leaders.contains(seat)
        let stake = player.hands.isEmpty ? player.bet ?? 0 : player.stake
        return VStack(spacing: 1) {
            HStack(spacing: 4) {
                if isTurn { Image(systemName: "play.fill").font(.system(size: 8)) }
                if isLeader { Image(systemName: "crown.fill").font(.system(size: 9)).foregroundStyle(.secondary) }
                Text(state.name(seat)).font(.system(size: 12, weight: .semibold))
            }
            HStack(spacing: 6) {
                Text(isAlive ? tally(player.chips) : "Fora").foregroundStyle(.secondary)
                if state.phase == .over, !player.hands.isEmpty {
                    Text((player.net > 0 ? "+" : "") + tally(player.net))
                        .foregroundStyle(player.net > 0 ? Theme.done : player.net < 0 ? Theme.error : Theme.ink)
                } else if stake > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "circle.circle.fill").font(.system(size: 9))
                        Text(tally(stake))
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
        .opacity(isAlive ? 1 : 0.6)
        .placed(in: layout.badges[seat], alignment: seat == 0 ? .leading : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(state.name(seat)): \(isAlive ? chips(player.chips) : "sem fichas")"
            + (stake > 0 ? ", aposta \(tally(stake))" : "")
            + player.hands.map { ", mão \(text($0))" }.joined())
    }
}

extension BlackjackLayout.Spot {
    var key: [Int] { [seat, index] }
}

extension View {
    /// Põe a view em um retângulo do espaço da mesa.
    func placed(in frame: CGRect, alignment: Alignment = .center) -> some View {
        self.frame(width: max(0, frame.width), height: max(0, frame.height), alignment: alignment)
            .offset(x: frame.minX, y: frame.minY)
    }
}
