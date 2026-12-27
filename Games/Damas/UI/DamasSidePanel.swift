import DamasRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Peças capturadas por cada lado e a lista de lances.
struct DamasSidePanel: View {
    let state: DamasState
    let session: GameSession<DamasRules>
    let isBlackAtBottom: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            player(isBlackAtBottom ? .white : .black)
            Divider()
            moves
            Divider()
            player(isBlackAtBottom ? .black : .white)
        }
    }

    private func player(_ color: DamasColor) -> some View {
        let start = state.position.rules.startingRows * state.position.geometry.side / 2
        let taken = max(0, start - state.position.count(of: color.opposite))
        let isTurn = state.ending == nil && state.position.sideToMove == color
        return HStack(spacing: 10) {
            DamasPieceView(piece: .init(color: color, isKing: false)).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(color.name).font(.headline)
                Text(state.opponent.level.flatMap { color != state.humanColor ? RoomNames.opponent ?? $0.name : nil } ?? (isTurn ? "Joga agora" : " "))
                    .font(.callout).foregroundStyle(Theme.quietInk)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(taken)").font(.title3.monospacedDigit().weight(.semibold))
                Text(taken == 1 ? "capturada" : "capturadas").font(.caption).foregroundStyle(Theme.quietInk)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var moves: some View {
        let list = session.match.map { $0.entries.prefix($0.cursor).map(\.move.notation) } ?? []
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if list.isEmpty { Text("Nenhum lance ainda").foregroundStyle(Theme.quietInk) }
                    ForEach(0..<(list.count + 1) / 2, id: \.self) { row in
                        HStack(spacing: 8) {
                            Text("\(row + 1).").foregroundStyle(Theme.quietInk).frame(width: 34, alignment: .trailing)
                            ForEach([2 * row, 2 * row + 1], id: \.self) { index in
                                Text(index < list.count ? list[index] : "")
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
        .accessibilityLabel("Lances")
    }
}
