import ReversiRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Contagem de cada cor e a lista de jogadas.
struct ReversiSidePanel: View {
    let state: ReversiState
    let session: GameSession<ReversiRules>

    var body: some View {
        // Quem está jogando contra o computador fica embaixo.
        let bottom = state.computerSeat == nil ? ReversiColor.black : state.humanColor
        VStack(alignment: .leading, spacing: 10) {
            player(bottom.opposite)
            player(bottom)
            Divider()
            moves
        }
    }

    private func player(_ color: ReversiColor) -> some View {
        let isTurn = !state.position.isOver && state.position.colorToMove == color
        let count = state.position.count(of: color)
        let role: String? = state.opponent.level.map { color == state.humanColor ? "Você" : RoomNames.opponent ?? $0.name }
        return HStack(spacing: 10) {
            ReversiDiscView(color: color).frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(color.name).font(.headline)
                if let role { Text(role).font(.callout).foregroundStyle(Theme.quietInk).lineLimit(1) }
            }
            Spacer(minLength: 4)
            Text("\(count)").font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.selection.opacity(isTurn ? 0.16 : 0), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection.opacity(isTurn ? 0.9 : 0), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ([color.name, role, count == 1 ? "1 peça" : "\(count) peças", isTurn ? "joga agora" : nil] as [String?])
                .compactMap(\.self).joined(separator: ", "))
    }

    /// As pretas sempre começam e quem passa também ocupa o lugar, então cada linha tem uma de cada cor.
    private var moves: some View {
        let list = reversiTurns(session.match)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if list.isEmpty { Text("Nenhuma jogada ainda").foregroundStyle(Theme.quietInk) }
                    ForEach(0..<(list.count + 1) / 2, id: \.self) { row in
                        HStack(spacing: 8) {
                            Text("\(row + 1).").foregroundStyle(Theme.quietInk).frame(width: 34, alignment: .trailing)
                            ForEach([2 * row, 2 * row + 1], id: \.self) { index in
                                Text(index < list.count ? list[index].text : "")
                                    .fontWeight(index == list.count - 1 ? .semibold : .regular)
                                    .foregroundStyle(index < list.count && list[index].point == nil ? Theme.quietInk : Color.primary)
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
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Jogadas")
    }
}
