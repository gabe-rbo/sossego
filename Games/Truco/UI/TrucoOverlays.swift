import CardCore
import CardUI
import SuiteUI
import SwiftUI
import TrucoRules

/// Nomes, falas, valor da mão, apelidos das manilhas e o cursor. Nada aqui recebe cliques.
struct TrucoOverlays: View {
    let state: TrucoRules.State
    let layout: TrucoLayout
    let cursor: Int?

    private static let cursorColor = Color(light: 0xC2620A, dark: 0xF08C1E)

    private var names: TrucoNames { TrucoNames(state.options) }
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: layout.metrics.cornerRadius, style: .continuous)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(layout.played) { played($0) }
            if !state.isPlayedBlind {
                ForEach(Array(state.hands[0].enumerated()), id: \.element) { index, card in
                    nickname(card, in: layout.hand[index])
                }
            }
            ForEach(layout.badges.keys.sorted(), id: \.self) { seatBadge($0) }
            if let speech = state.speech(of: 0) {
                Bubble(text: speech).placed(in: layout.mySpeech, alignment: .leading)
            }
            center
            if state.vira != nil {
                Tag(text: "Vira", size: tagSize).placed(in: layout.vira, alignment: .bottom)
            }
            if let cursor {
                shape.strokeBorder(Self.cursorColor, style: StrokeStyle(lineWidth: 3, dash: [5, 3]))
                    .placed(in: layout.hand[cursor])
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private var tagSize: CGFloat { max(9, min(13, layout.metrics.width * 0.17)) }

    @ViewBuilder private func nickname(_ card: Card, in frame: CGRect) -> some View {
        if let name = state.options.nickname(card, vira: state.vira) {
            Tag(text: name, size: tagSize).placed(in: frame, alignment: .bottom)
        }
    }

    private func played(_ item: TrucoLayout.Played) -> some View {
        ZStack {
            // As vazas passadas recuam; a carta que manda na atual ganha um contorno e uma coroa.
            if !item.isCurrent {
                shape.fill(.black.opacity(0.28))
                    .mask(alignment: .leading) { Rectangle().frame(width: item.visibleWidth) }
            }
            if item.isCurrent, item.isWinning, !item.isCovered {
                shape.strokeBorder(Theme.selection, lineWidth: 3)
                Image(systemName: "crown.fill")
                    .font(.system(size: tagSize))
                    .foregroundStyle(.white)
                    .padding(4)
                    .background(Theme.selection, in: .circle)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .offset(x: 5, y: -5)
            }
            if item.isCurrent, !item.isCovered { nickname(item.card, in: CGRect(origin: .zero, size: item.frame.size)) }
        }
        .placed(in: item.frame)
        .accessibilityHidden(true)
    }

    private func seatBadge(_ seat: Int) -> some View {
        let isTurn = state.phase != .over && TrucoRules.seatToMove(in: state)?.index == seat
        let isLeft = seat == 3, isRight = seat == 1 && state.options.table == .pairs
        return HStack(spacing: 6) {
            if isRight, let speech = state.speech(of: seat) { Bubble(text: speech) }
            HStack(spacing: 3) {
                if isTurn { Image(systemName: "play.fill").font(.system(size: 8)) }
                Text(names.seat(seat)).font(.system(size: 12, weight: .semibold))
                if state.starter == seat { Image(systemName: "hand.raised.fill").font(.system(size: 9)) }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background {
                if isTurn { Capsule().fill(Theme.cell).strokeBorder(Theme.selection, lineWidth: 2) }
            }
            if !isRight, let speech = state.speech(of: seat) { Bubble(text: speech) }
        }
        .lineLimit(1)
        .fixedSize()
        .placed(in: layout.badges[seat]!, alignment: isLeft ? .leading : isRight ? .trailing : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(names.seat(seat)), \(quantity(state.hands[seat].count, "carta", "cartas"))"
            + (state.starter == seat ? ", é o mão" : "") + (state.speech(of: seat).map { ". Disse: \($0)" } ?? ""))
    }

    // MARK: Meio da mesa

    private var center: some View {
        VStack(spacing: 5) {
            Text(state.pendingStake.map { "Vale \($0)?" } ?? "Vale \(state.stake)")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(state.phase == .answer ? Theme.error : .primary)
            HStack(spacing: 6) { ForEach(0..<3, id: \.self) { trickMark($0) } }
            Text("\(names.team(0)) \(state.scores[0]) × \(state.scores[1]) \(names.team(1))")
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.primary.opacity(0.06), in: .rect(cornerRadius: 12, style: .continuous))
        .placed(in: layout.center, alignment: state.vira == nil ? .center : .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(centerLabel)
    }

    /// Uma marca por vaza: cheia para o seu lado, X para o outro, igual no empate.
    private func trickMark(_ index: Int) -> some View {
        let results = state.finishedTricks
        let (symbol, color): (String, Color) = if !results.indices.contains(index) {
            ("circle", Theme.faintInk)
        } else {
            switch results[index].team {
            case 0: ("checkmark.circle.fill", Theme.done)
            case 1: ("xmark.circle.fill", Theme.error)
            default: ("equal.circle.fill", Theme.faintInk)
            }
        }
        return Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(color)
    }

    private var centerLabel: String {
        let tricks = state.finishedTricks.enumerated().map { index, result in
            "\(index + 1)ª vaza: \(result.team.map(names.team) ?? "empate")"
        }
        return (["A mão vale \(state.pendingStake ?? state.stake)", "Placar: \(names.team(0)) \(state.scores[0]), "
            + "\(names.team(1)) \(state.scores[1])"] + tricks).joined(separator: ". ")
    }
}

/// Uma etiqueta opaca sobre as cartas.
private struct Tag: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.onBlock)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Theme.block, in: .capsule)
            .padding(.bottom, 3)
    }
}

private struct Bubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.cell, in: .capsule)
            .overlay { Capsule().strokeBorder(Theme.line, lineWidth: 1) }
    }
}
