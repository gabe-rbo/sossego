import LatinKit
import SuiteCore
import SuiteUI
import SwiftUI
import TowersRules

/// O tabuleiro e a fileira de números. A casa escolhida vive aqui: o teclado e os botões agem nela.
struct TowersBoardView: View {
    let state: TowersState
    let hint: LatinHint?
    let session: GameSession<TowersRules>
    let requestHint: () -> Void

    @State private var selected: Int?
    @State private var isNoting = false
    @FocusState private var isFocused: Bool

    private var side: Int { state.board.side }

    var body: some View {
        GeometryReader { proxy in
            // Os botões ficam onde o tabuleiro perde menos: ao lado em janelas largas, embaixo nas altas.
            let isWide = proxy.size.width - 150 > proxy.size.height - 104
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 14))
            layout {
                board
                if !state.isSolved { controls(isWide: isWide) }
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: state.board) {
            selected = nil
            isFocused = true
        }
        // A dica leva o olhar para a casa de que ela fala.
        .onChange(of: hint) { _, hint in
            if let target = hint?.targets.first { selected = target }
        }
    }

    // MARK: Tabuleiro

    private var board: some View {
        GeometryReader { proxy in
            let layout = TowersLayout(side: side, fitting: proxy.size)
            let painter = TowersPainter(state: state, layout: layout, selected: selected, hint: hint)

            Canvas { context, _ in painter.draw(&context) }
                .frame(width: layout.length, height: layout.length)
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { tap in
                    isFocused = true
                    if let cell = layout.cell(at: tap.location) { selected = cell }
                })
                .accessibilityLabel("Tabuleiro de Torres")
                .accessibilityChildren { accessibleElements(layout) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func accessibleElements(_ layout: TowersLayout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(state.entries.values.indices, id: \.self) { cell in
                let frame = layout.rect(cell)
                Rectangle()
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .accessibilityLabel(label(cell))
                    .accessibilityAddTraits(selected == cell ? .isSelected : [])
                    .accessibilityAction { selected = cell }
            }
            ForEach(state.board.clues.indices.filter { state.board.clues[$0] != nil }, id: \.self) { index in
                let frame = layout.rect(ofClue: index)
                Rectangle()
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .accessibilityLabel(label(clue: index))
            }
        }
    }

    private func label(_ cell: Int) -> String {
        var parts = ["Linha \(cell / side + 1), coluna \(cell % side + 1)"]
        let entries = state.entries
        if entries.values[cell] != 0 {
            parts.append("torre \(entries.values[cell])")
            if state.board.givens[cell] != 0 { parts.append("do enunciado") }
            if entries.conflicts.contains(cell) { parts.append("repetida") }
        } else if !entries.notes[cell].isEmpty {
            parts.append("vazia, anotações \(entries.notes[cell].digits.map(String.init).joined(separator: ", "))")
        } else {
            parts.append("vazia")
        }
        if hint?.targets.contains(cell) == true { parts.append("indicada pela dica") }
        return parts.joined(separator: ", ")
    }

    private func label(clue index: Int) -> String {
        let status = switch state.status(ofClue: index) {
        case .open: ""
        case .satisfied: ", cumprida"
        case .wrong: ", não combina com as torres"
        }
        return state.board.name(ofClue: index).dropFirst(2).sentenceCased + status
    }

    // MARK: Botões

    private func controls(isWide: Bool) -> some View {
        // De pé, números e ferramentas dividem a mesma largura; o último ímpar ocupa a linha inteira.
        let width: CGFloat = 120, half = (width - 6) / 2
        let rows = isWide ? stride(from: 1, through: side, by: 2).map { Array($0...min($0 + 1, side)) } : [Array(1...side)]
        let actions = isWide ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(spacing: isWide ? 16 : 10) {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(rows, id: \.self) { row in GridRow { ForEach(row, id: \.self) { digit in
                    let left = state.entries.remaining[digit - 1]
                    Button {
                        enter(digit)
                    } label: {
                        VStack(spacing: 0) {
                            Text("\(digit)").font(.title2.weight(.semibold)).fontDesign(.rounded)
                            Text("\(left)").font(.caption2).foregroundStyle(Theme.quietInk)
                        }
                        .frame(width: (isWide ? (row.count == 1 ? width : half) : 48) - 22, height: 38)
                    }
                    .buttonStyle(.action)
                    .available(left > 0)
                    .accessibilityLabel("Altura \(digit), faltam \(left)")
                    .gridCellColumns(isWide && row.count == 1 ? 2 : 1)
                } } }
            }
            .fixedSize()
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
                .help("Escreve em cada casa vazia as alturas que ainda não estão na linha nem na coluna")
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
        case .delete, .deleteForward: erase()
        default:
            if let digit = Int(press.characters), (1...side).contains(digit) {
                if press.phase == .down { enter(digit) }
                return .handled
            }
            switch press.characters.lowercased() {
            case "n": if press.phase == .down { isNoting.toggle() }
            case "h": if press.phase == .down { requestHint() }
            case "0", " ", "\u{7F}", "\u{8}": erase()
            default: return .ignored
            }
        }
        return .handled
    }
}

private extension Substring {
    var sentenceCased: String { prefix(1).uppercased() + dropFirst() }
}
