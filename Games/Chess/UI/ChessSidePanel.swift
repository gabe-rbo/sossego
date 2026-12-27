import ChessRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Capturas, vantagem de material e a lista de lances.
struct ChessSidePanel: View {
    let state: ChessState
    let session: GameSession<ChessRules>
    let isBlackAtBottom: Bool

    @State private var record = ChessMoveRecord()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            captures(by: isBlackAtBottom ? .white : .black)
            Divider()
            moves
            Divider()
            captures(by: isBlackAtBottom ? .black : .white)
        }
        .onChange(of: state.position, initial: true) {
            if let match = session.match { record.update(from: match) }
        }
    }

    private func captures(by color: ChessColor) -> some View {
        let taken = state.capturedPieces(of: color.opposite)
        let lead = state.position.materialBalance * (color == .white ? 1 : -1)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(color.name).font(.headline)
                if let level = state.opponent.level, color != state.humanColor {
                    Text(RoomNames.opponent ?? level.name).font(.callout).foregroundStyle(Theme.quietInk)
                }
                Spacer()
                if lead > 0 {
                    Text("+\(lead)").font(.callout.monospacedDigit()).foregroundStyle(Theme.quietInk)
                }
            }
            // Sobre a cor de uma casa clara, as peças pretas também aparecem no modo escuro.
            HStack(spacing: -10) {
                ForEach(Array(taken.enumerated()), id: \.offset) { _, piece in
                    ChessPieceView(piece).frame(width: 22, height: 22)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(ChessStyle.lightSquare.opacity(taken.isEmpty ? 0.25 : 1), in: .rect(cornerRadius: 8))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description(color, taken, lead))
    }

    private func description(_ color: ChessColor, _ taken: [ChessPiece], _ lead: Int) -> String {
        let names = taken.isEmpty ? "nada" : taken.map(\.kind.name).joined(separator: ", ")
        let advantage = lead > 0 ? ". Vantagem de \(lead)" : ""
        let player = if let level = state.opponent.level, color != state.humanColor {
            RoomNames.opponent.map { ", \($0)" } ?? ", computador no nível \(level.name)"
        } else { "" }
        return "\(color.name)\(player), capturaram: \(names)\(advantage)"
    }

    private var moves: some View {
        let count = record.count
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if count == 0 {
                        Text("Nenhum lance ainda").foregroundStyle(Theme.quietInk)
                    }
                    ForEach(0..<(count + 1) / 2, id: \.self) { row in
                        HStack(spacing: 8) {
                            Text("\(row + 1).")
                                .foregroundStyle(Theme.quietInk)
                                .frame(width: 34, alignment: .trailing)
                            move(at: 2 * row)
                            move(at: 2 * row + 1)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .font(.body.monospacedDigit())
            }
            .onChange(of: count, initial: true) {
                if count > 0 { proxy.scrollTo((count - 1) / 2, anchor: .bottom) }
            }
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Lances")
    }

    private func move(at index: Int) -> some View {
        Text(index < record.count ? record.notation[index] : "")
            .fontWeight(index == record.count - 1 ? .semibold : .regular)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A notação de cada lance, calculada uma vez só. Desfazer e refazer não recalculam nada.
struct ChessMoveRecord {
    private var played: [ChessMove] = []
    /// `positions[i]` é a posição depois de `i` lances.
    private var positions: [ChessPosition] = []
    private(set) var notation: [String] = []
    /// Lances em vigor; `notation` pode guardar outros, desfeitos.
    private(set) var count = 0

    mutating func update(from match: Match<ChessRules>) {
        if positions.first != match.initialState.position {
            positions = [match.initialState.position]
            played = []
            notation = []
        }
        let current = match.entries.prefix(match.cursor).map(\.move)
        let common = zip(played, current).prefix { $0 == $1 }.count
        if common < current.count {
            played.removeSubrange(common...)
            notation.removeSubrange(common...)
            positions.removeSubrange((common + 1)...)
            for move in current[common...] {
                let position = positions[positions.count - 1]
                guard let san = position.san(for: move), let next = position.applying(move) else { break }
                played.append(move)
                notation.append(san)
                positions.append(next)
            }
        }
        count = min(current.count, notation.count)
    }
}
