import HexRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O tabuleiro com mouse, teclado, VoiceOver e o botão da troca.
struct HexBoardView: View {
    let state: HexState
    let session: GameSession<HexRules>

    @State private var hover: GridPoint?
    /// `nil` é o centro. Um clique leva o cursor até a casa e o esconde.
    @State private var cursor: GridPoint?
    @State private var isCursorVisible = false
    @FocusState private var isFocused: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// É a vez de uma pessoa e ela pode agir.
    private var canPlay: Bool {
        isEnabled && session.acceptsInput && state.colorToMove.seat != state.computerSeat
    }

    var body: some View {
        // Sobreposto à área toda: o canto de cima à direita do losango é vazio, e o tabuleiro não muda de
        // tamanho quando o botão aparece.
        ZStack(alignment: .topTrailing) {
            board
            if state.canSwap, canPlay { swapPanel }
        }
    }

    private var board: some View {
        GeometryReader { proxy in
            let geometry = HexGeometry(side: state.board.side, fitting: proxy.size)
            HexCanvas(
                geometry: geometry, state: state,
                preview: hover.flatMap { canPlay && state.board[$0] == nil ? $0 : nil },
                cursor: isCursorVisible && isFocused && state.winner == nil ? keyboardCell : nil,
                shown: Double(state.moveCount))
                .animation(reduceMotion ? nil : Theme.motion, value: state.moveCount)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    let cell: GridPoint? = if case .active(let location) = phase {
                        geometry.point(at: location)
                    } else {
                        nil
                    }
                    if cell != hover { hover = cell }
                }
                .gesture(DragGesture(minimumDistance: 0).onEnded { drag in
                    isFocused = true
                    isCursorVisible = false
                    if let cell = geometry.point(at: drag.startLocation), geometry.point(at: drag.location) == cell {
                        cursor = cell
                        place(cell)
                    }
                })
                .accessibilityLabel("Tabuleiro")
                .accessibilityChildren { accessibleCells(geometry) }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onAppear { isFocused = true }
    }

    private var swapPanel: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Button("Trocar a pedra", systemImage: "arrow.left.arrow.right", action: swap)
                .buttonStyle(.glass)
                .help("Ficar com a pedra do adversário (T)")
            Text("Ela fica azul, espelhada pela diagonal")
                .font(.caption)
                .foregroundStyle(Theme.quietInk)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 130, alignment: .trailing)
        }
    }

    private var keyboardCell: GridPoint {
        cursor ?? GridPoint(state.board.side / 2, state.board.side / 2)
    }

    private func place(_ point: GridPoint) {
        guard canPlay else { return }
        session.play(.place(point))
    }

    private func swap() {
        guard canPlay, state.canSwap else { return }
        session.play(.swap)
        isFocused = true
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        // Com a partida encerrada, Return fica para o botão "Jogar de novo".
        guard state.winner == nil, press.modifiers.isDisjoint(with: [.command, .control, .option]) else {
            return .ignored
        }
        let direction: GridDirection? = switch press.key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        case .rightArrow: .right
        default: nil
        }
        if let direction {
            // O primeiro toque só mostra onde o cursor está.
            let moved = keyboardCell.moved(direction)
            if isCursorVisible, state.board.size.contains(moved) { cursor = moved }
            isCursorVisible = true
            // A prévia do ponteiro parado confundiria com o cursor.
            hover = nil
            return .handled
        }
        if press.key == .space || press.key == .return {
            // Segurar a tecla não joga várias vezes.
            if press.phase == .down {
                if isCursorVisible { place(keyboardCell) } else { isCursorVisible = true }
            }
            return .handled
        }
        guard press.characters.lowercased() == "t", state.canSwap else { return .ignored }
        if press.phase == .down { swap() }
        return .handled
    }

    private func accessibleCells(_ geometry: HexGeometry) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(state.board.size.points, id: \.self) { point in
                Rectangle()
                    .frame(width: geometry.radius * 1.5, height: geometry.radius * 1.5)
                    .accessibilityLabel(label(for: point))
                    .accessibilityAction { place(point) }
                    // Por último: `position` ocupa a área toda, e o quadro do VoiceOver seria o do tabuleiro.
                    .position(geometry.center(of: point))
            }
        }
    }

    private func label(for point: GridPoint) -> String {
        let content = switch state.board[point] {
        case nil: "vazia"
        case .red: "pedra vermelha"
        case .blue: "pedra azul"
        }
        return "\(point.hexName), \(content)" + (point == state.lastStone ? ", última jogada" : "")
    }
}
