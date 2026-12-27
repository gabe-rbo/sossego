import QuatroEmLinhaRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Quem joga com qual cor e a lista de jogadas.
struct FourSidePanel: View {
    let state: FourState
    let session: GameSession<QuatroEmLinhaRules>

    var body: some View {
        // Quem está jogando contra o computador fica embaixo.
        let bottom = state.computerSeat == nil ? FourColor.green : state.humanColor
        VStack(alignment: .leading, spacing: 10) {
            player(bottom.opposite)
            player(bottom)
            Divider()
            moves
        }
    }

    private func player(_ color: FourColor) -> some View {
        let isTurn = state.ending == nil && state.position.colorToMove == color
        let role: String? = state.opponent.level.map { color == state.humanColor ? "Você" : RoomNames.opponent ?? $0.name }
        return HStack(spacing: 10) {
            FourPieceView(color: color).frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(color.name).font(.headline)
                if let role { Text(role).font(.callout).foregroundStyle(Theme.quietInk).lineLimit(1) }
            }
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.selection.opacity(isTurn ? 0.16 : 0), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection.opacity(isTurn ? 0.9 : 0), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ([color.name, role, isTurn ? "joga agora" : nil] as [String?]).compactMap(\.self).joined(separator: ", "))
    }

    private func text(_ move: FourMove) -> String {
        switch move {
        case .drop(let column): "coluna \(column + 1)"
        case .pop(let column): "tira da \(column + 1)"
        }
    }

    private var moves: some View {
        let list = session.match.map { $0.entries.prefix($0.cursor).map(\.move) } ?? []
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if list.isEmpty { Text("Nenhuma jogada ainda").foregroundStyle(Theme.quietInk) }
                    ForEach(0..<(list.count + 1) / 2, id: \.self) { row in
                        HStack(spacing: 8) {
                            Text("\(row + 1).").foregroundStyle(Theme.quietInk).frame(width: 28, alignment: .trailing)
                            ForEach([2 * row, 2 * row + 1], id: \.self) { index in
                                Text(index < list.count ? text(list[index]) : "")
                                    .fontWeight(index == list.count - 1 ? .semibold : .regular)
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
