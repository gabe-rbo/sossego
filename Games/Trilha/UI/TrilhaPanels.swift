import SuiteCore
import SuiteUI
import SwiftUI
import TrilhaRules

/// Uma faixa por jogador: quem é, as peças que faltam pôr e quantas já perdeu.
struct TrilhaPlayerBar: View {
    let state: TrilhaState
    let color: TrilhaColor

    static let height: CGFloat = 38

    var body: some View {
        let position = state.position
        let isTurn = state.ending == nil && position.colorToMove == color
        let hand = position.hand(of: color), lost = position.rules.pieces - position.total(color)
        let role = state.opponent.level.map { color == state.humanColor ? "Você" : RoomNames.opponent ?? $0.name }
        HStack(spacing: 8) {
            TrilhaPieceView(color: color).frame(width: 24, height: 24)
            Text(role ?? color.name).font(.headline).lineLimit(1)
            Spacer(minLength: 4)
            if hand > 0 {
                HStack(spacing: -7) {
                    ForEach(0..<hand, id: \.self) { _ in TrilhaPieceView(color: color).frame(width: 18, height: 18) }
                }
                Text("a pôr").font(.callout).foregroundStyle(.secondary)
            } else {
                Text(position.canFly(color) ? "3 peças, voando" : quantity(position.onBoard(color), "peça", "peças"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            if lost > 0 {
                Text(lost == 1 ? "perdeu 1" : "perdeu \(lost)").font(.callout.weight(.semibold))
            }
        }
        .monospacedDigit()
        .padding(.horizontal, 10)
        .frame(height: Self.height)
        .background(Theme.selection.opacity(isTurn ? 0.16 : 0), in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.selection.opacity(isTurn ? 0.9 : 0), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([
            color.name, role, hand > 0 ? quantity(hand, "peça", "peças") + " a pôr" : nil, "\(position.onBoard(color)) no tabuleiro",
            lost > 0 ? "perdeu \(lost)" : nil, isTurn ? "joga agora" : nil,
        ].compactMap(\.self).joined(separator: ", "))
    }
}

struct TrilhaMoveList: View {
    let session: GameSession<TrilhaRules>

    var body: some View {
        let list = session.match.map { $0.entries.prefix($0.cursor).map(\.move.name) } ?? []
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if list.isEmpty { Text("Nenhuma jogada ainda").foregroundStyle(.secondary) }
                    ForEach(0..<(list.count + 1) / 2, id: \.self) { row in
                        HStack(spacing: 8) {
                            Text("\(row + 1).").foregroundStyle(.secondary).frame(width: 30, alignment: .trailing)
                            ForEach([2 * row, 2 * row + 1], id: \.self) { index in
                                Text(index < list.count ? list[index] : "")
                                    .fontWeight(index == list.count - 1 ? .semibold : .regular)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .font(.body.monospacedDigit())
            }
            .onChange(of: list.count, initial: true) {
                if !list.isEmpty { proxy.scrollTo((list.count - 1) / 2, anchor: .bottom) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Jogadas")
    }
}
