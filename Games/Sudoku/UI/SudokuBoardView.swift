import SudokuRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O tabuleiro e a fileira de números. A casa escolhida vive aqui: o teclado e os botões agem nela.
struct SudokuBoardView: View {
    let state: SudokuState
    let hint: SudokuHint?
    let session: GameSession<SudokuRules>
    let requestHint: () -> Void

    @State private var selected: Int?
    @State private var isNoting = false
    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            // Os botões ficam onde o tabuleiro perde menos: ao lado em janelas largas, embaixo nas altas.
            let isWide = proxy.size.width - 170 > proxy.size.height - 104
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 14))
            layout {
                board
                controls(isWide: isWide)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: state.givens) {
            selected = nil
            isFocused = true
        }
        // A dica leva o olhar para a casa de que ela fala.
        .onChange(of: hint?.target) { _, target in
            if let target { selected = target }
        }
    }

    // MARK: Tabuleiro

    private var board: some View {
        GeometryReader { proxy in
            let side = state.side
            let cell = max(1, min(GridMetrics.largestCell, min(proxy.size.width, proxy.size.height) / CGFloat(side)).rounded(.down))
            let painter = SudokuPainter(state: state, selected: selected, hint: hint, cell: cell)

            Canvas { context, _ in painter.draw(&context) }
                .frame(width: cell * CGFloat(side), height: cell * CGFloat(side))
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { tap in
                    let row = Int(tap.location.y / cell), column = Int(tap.location.x / cell)
                    guard (0..<side).contains(row), (0..<side).contains(column) else { return }
                    selected = row * side + column
                    isFocused = true
                })
                .accessibilityLabel("Tabuleiro de Sudoku")
                .accessibilityChildren { accessibleCells(cell) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func accessibleCells(_ cell: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(state.values.indices, id: \.self) { i in
                Rectangle()
                    .frame(width: cell, height: cell)
                    .offset(x: CGFloat(i % state.side) * cell, y: CGFloat(i / state.side) * cell)
                    .accessibilityLabel(label(i))
                    .accessibilityAddTraits(selected == i ? .isSelected : [])
                    .accessibilityAction { selected = i }
            }
        }
    }

    private func label(_ i: Int) -> String {
        var parts = ["Linha \(i / state.side + 1), coluna \(i % state.side + 1)"]
        if state.values[i] != 0 {
            parts.append("\(state.values[i])")
            if state.givens[i] != 0 { parts.append("do enunciado") }
            if state.conflicts.contains(i) { parts.append("repetido") }
        } else if state.notes[i] != 0 {
            parts.append("vazia, anotações \(state.notes[i].digits.map(String.init).joined(separator: ", "))")
        } else {
            parts.append("vazia")
        }
        if hint?.target == i { parts.append("indicada pela dica") }
        return parts.joined(separator: ", ")
    }

    // MARK: Botões

    private func controls(isWide: Bool) -> some View {
        // De pé, números e ferramentas dividem a mesma largura, três números por linha.
        let width: CGFloat = 150, third = (width - 12) / 3
        let rows = isWide ? stride(from: 1, through: state.side, by: 3).map { Array($0...min($0 + 2, state.side)) } : [Array(1...state.side)]
        let actions = isWide ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(spacing: isWide ? 16 : 10) {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(rows, id: \.self) { row in GridRow { ForEach(row, id: \.self) { digit in
                    let left = state.remaining[digit - 1]
                    Button {
                        enter(digit)
                    } label: {
                        VStack(spacing: 0) {
                            Text("\(digit)").font(.title2.weight(.semibold)).fontDesign(.rounded)
                            Text("\(left)").font(.caption2).foregroundStyle(Theme.quietInk)
                        }
                        .frame(width: isWide ? third - 22 : 26, height: 38)
                    }
                    .buttonStyle(.action)
                    .available(left > 0)
                    .accessibilityLabel("Número \(digit), faltam \(left)")
                } } }
            }
            actions {
                Toggle(isOn: $isNoting) { Label("Anotar", systemImage: "pencil").frame(maxWidth: isWide ? .infinity : nil) }
                    .toggleStyle(.button)
                    .help("Anotar (N)")
                Button(action: erase) { Label("Apagar", systemImage: "eraser").frame(maxWidth: isWide ? .infinity : nil) }
                    .help("Apagar (Delete)")
                Button {
                    session.play(.fillNotes)
                    isFocused = true
                } label: {
                    Label("Anotar tudo", systemImage: "square.grid.3x3").frame(maxWidth: isWide ? .infinity : nil)
                }
                .help("Escreve os candidatos de todas as casas vazias")
            }
            .buttonStyle(.action)
            .frame(width: isWide ? width : nil)
        }
        .fixedSize()
        .disabled(!session.acceptsInput)
    }

    // MARK: Ações

    private func enter(_ digit: Int) {
        isFocused = true
        guard let selected else { return }
        session.play(isNoting ? .toggleNote(cell: selected, digit: digit) : .place(cell: selected, digit: digit))
    }

    private func erase() {
        isFocused = true
        if let selected { session.play(.erase(cell: selected)) }
    }

    private func move(_ rows: Int, _ columns: Int) {
        let side = state.side
        guard let current = selected else {
            selected = 0
            return
        }
        let row = min(side - 1, max(0, current / side + rows)), column = min(side - 1, max(0, current % side + columns))
        selected = row * side + column
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .upArrow: move(-1, 0)
        case .downArrow: move(1, 0)
        case .leftArrow: move(0, -1)
        case .rightArrow: move(0, 1)
        case .delete, .deleteForward:
            erase()
        default:
            if let digit = Int(press.characters), (1...state.side).contains(digit) {
                if press.phase == .down { enter(digit) }
                return .handled
            }
            switch press.characters.lowercased() {
            case "n": if press.phase == .down { isNoting.toggle() }
            case "h": if press.phase == .down { requestHint() }
            case "0", " ": erase()
            default: return .ignored
            }
        }
        return .handled
    }
}
