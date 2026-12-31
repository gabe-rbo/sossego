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
                tag("Vira", in: layout.vira)
            }
            if let cursor {
                shape.strokeBorder(Self.cursorColor, style: StrokeStyle(lineWidth: 3, dash: [5, 3]))
                    .placed(in: layout.hand[cursor])
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private var tagSize: CGFloat { max(10, min(13, layout.metrics.width * 0.17)) }

    @ViewBuilder private func nickname(_ card: Card, in frame: CGRect) -> some View {
        if let name = state.options.nickname(card, vira: state.vira) {
            tag(name, in: frame)
        }
    }

    /// Onde começa a etiqueta: na faixa livre da carta, entre o índice, no alto, e o desenho do naipe, embaixo.
    private var tagTop: CGFloat { layout.metrics.width * 0.32 + max(0, (layout.metrics.width * 0.32 - Tag.height(tagSize)) / 2) }

    private func tag(_ text: String, in frame: CGRect) -> some View {
        Tag(text: text, size: tagSize)
            .placed(in: CGRect(x: frame.minX, y: frame.minY + tagTop, width: frame.width, height: Tag.height(tagSize)))
    }

    private func played(_ item: TrucoLayout.Played) -> some View {
        ZStack {
            // As vazas passadas recuam; a carta que manda na atual ganha um contorno e uma coroa.
            if !item.isCurrent {
                shape.fill(.black.opacity(0.2))
                    .mask(alignment: .leading) { Rectangle().frame(width: item.visibleWidth) }
            }
            if item.isCurrent, item.isWinning, !item.isCovered {
                shape.strokeBorder(Theme.selection, lineWidth: 3)
                Image(systemName: "crown.fill")
                    .font(.system(size: tagSize))
                    .foregroundStyle(.white)
                    .frame(width: tagSize + 10, height: tagSize + 10)
                    .background(Theme.selection, in: .circle)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    // Acima do apelido, que numa carta estreita chega até aqui.
                    .offset(x: 5, y: min(-5, tagTop - tagSize - 11))
            }
            if item.isCurrent, !item.isCovered {
                nickname(item.card, in: CGRect(origin: .zero, size: item.frame.size))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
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
                .foregroundStyle(state.phase == .answer ? Theme.errorInk : .primary)
            HStack(spacing: 6) { ForEach(0..<3, id: \.self) { trickMark($0) } }
            Text("\(names.team(0)) \(state.scores[0]) × \(state.scores[1]) \(names.team(1))")
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.quietInk)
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
        let games = state.options.length == .single ? []
            : ["Partidas: \(names.team(0)) \(state.games[0]), \(names.team(1)) \(state.games[1])"]
        return (["A mão vale \(state.pendingStake ?? state.stake)", "Placar: \(names.team(0)) \(state.scores[0]), "
            + "\(names.team(1)) \(state.scores[1])"] + games + tricks).joined(separator: ". ")
    }
}

/// Uma etiqueta opaca sobre as cartas.
private struct Tag: View {
    let text: String
    let size: CGFloat

    static func height(_ size: CGFloat) -> CGFloat { (size * 1.2 + 3).rounded() }

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.onBlock)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .frame(height: Self.height(size))
            .background(Theme.block, in: .capsule)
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
