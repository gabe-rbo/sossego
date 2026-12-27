import FillingRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O tabuleiro e a fileira de números. As casas escolhidas vivem aqui: o teclado e os botões agem nelas.
struct FillingBoardView: View {
    let state: FillingState
    let analysis: FillingAnalysis
    let hint: FillingHint?
    let session: GameSession<FillingRules>
    let requestHint: () -> Void

    /// A primeira é onde a escolha começou.
    @State private var selected: [Int] = []
    @State private var stroke: Stroke?

    private struct Stroke {
        /// O número que o arrasto espalha, zero para apagar ou `nil` se ele só escolhe casas.
        let number: Int?
        var cells: [Int]
        var isDrag = false
    }

    var body: some View {
        GeometryReader { proxy in
            // Os botões ficam onde o tabuleiro perde menos: ao lado em janelas largas, embaixo nas altas.
            let isWide = proxy.size.width - 170 > proxy.size.height - 104
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 14))
            layout {
                board
                if !analysis.isSolved { controls(isWide: isWide) }
            }
        }
        .onChange(of: state) { stroke = nil }
        .onChange(of: state.board) { selected = [] }
    }

    // MARK: Tabuleiro

    private var board: some View {
        var painter = FillingPainter(state: state, analysis: analysis, hint: hint, selected: Set(selected))
        if let stroke, stroke.isDrag, let number = stroke.number { painter.preview = changes(number, in: stroke.cells) }
        return GridBoard(size: state.board.size, label: label, onPointer: point, onKey: key, draw: painter.draw)
    }

    private func label(_ point: GridPoint) -> String {
        let cell = state.board.size.index(point), value = state.values[cell]
        var parts = ["Linha \(point.row + 1), coluna \(point.column + 1)", value == 0 ? "vazia" : "\(value)"]
        if state.board.givens[cell] != 0 { parts.append("impresso") }
        if let status = analysis.status[cell], let region = analysis.regions.first(where: { $0.cells.contains(cell) }) {
            switch status {
            case .growing: parts.append("região com \(region.cells.count) de \(value) casas")
            case .complete: parts.append("região completa")
            case .tooBig: parts.append("região grande demais, com \(region.cells.count) casas")
            case .closed: parts.append("região sem espaço, com \(region.cells.count) de \(value) casas")
            }
        }
        if selected.contains(cell) { parts.append("escolhida") }
        if hint?.move.changes.contains(where: { $0.cell == cell }) == true { parts.append("indicada pela dica") }
        if hint?.evidence.contains(cell) == true { parts.append("destacada pela dica") }
        if hint?.closedExits.contains(cell) == true { parts.append("saída descartada pela dica") }
        return parts.joined(separator: ", ")
    }

    // MARK: Números

    /// Só o que muda, sem mexer nos números impressos.
    private func changes(_ number: Int, in cells: [Int]) -> [FillingMove.Change] {
        cells.filter { state.board.givens[$0] == 0 && state.values[$0] != number }.map { .init(cell: $0, number: number) }
    }

    private func write(_ number: Int, in cells: [Int]) {
        let changes = changes(number, in: cells)
        if !changes.isEmpty { session.play(FillingMove(changes: changes)) }
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        let cell = event.cell.map(state.board.size.index)
        switch event.phase {
        case .began:
            stroke = nil
            guard session.acceptsInput, let cell else { return }
            let value = state.values[cell]
            stroke = Stroke(number: event.button == .secondary ? 0 : value == 0 ? nil : value, cells: [cell])
            if event.button == .primary { selected = [cell] }
        case .moved:
            extend(to: cell)
        case .ended:
            extend(to: cell)
            guard let finished = stroke else { return }
            stroke = nil
            // Sem arrastar, o botão direito apaga a casa e o principal só a escolhe.
            if let number = finished.number, finished.isDrag || number == 0 {
                write(number, in: finished.cells)
                selected = []
            }
        }
    }

    private func extend(to cell: Int?) {
        guard var next = stroke, let cell, let last = next.cells.last, cell != last else { return }
        let size = state.board.size
        for point in size.point(last).path(to: size.point(cell)) {
            let step = size.index(point)
            // Voltar pelo mesmo caminho desfaz o passo.
            if next.cells.count > 1, next.cells[next.cells.count - 2] == step {
                next.cells.removeLast()
            } else if !next.cells.contains(step) {
                next.cells.append(step)
            }
        }
        next.isDrag = true
        if next.number == nil { selected = next.cells }
        stroke = next
    }

    // MARK: Teclado

    private func key(_ point: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let cell = state.board.size.index(point)
        let number: Int
        switch press.key {
        case .delete, .deleteForward: number = 0
        default:
            switch press.characters.lowercased() {
            case "h":
                if press.phase == .down { requestHint() }
                return true
            case "0", "x", " ", "\u{7F}", "\u{8}": number = 0
            default:
                guard let digit = Int(press.characters), (1...FillingBoard.highest).contains(digit) else { return false }
                number = digit
            }
        }
        if press.phase == .down {
            // O cursor do teclado pode ter saído das casas escolhidas: aí vale a dele.
            if selected.first != cell { selected = [cell] }
            write(number, in: selected)
        }
        return true
    }

    // MARK: Botões

    private func controls(isWide: Bool) -> some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(42), spacing: 6), count: isWide ? 3 : FillingBoard.highest), spacing: 6) {
                ForEach(1...FillingBoard.highest, id: \.self) { digit in
                    Button { write(digit, in: selected) } label: {
                        Text("\(digit)").font(.title2.weight(.semibold)).fontDesign(.rounded).frame(width: 20, height: 28)
                    }
                    .buttonStyle(.glass)
                    .accessibilityLabel("Escrever \(digit)")
                }
            }
            .fixedSize()
            Button("Apagar", systemImage: "eraser") { write(0, in: selected) }
                .buttonStyle(.glass)
                .help("Apagar (Delete)")
        }
        .fixedSize()
        // Os botões não tiram o teclado do tabuleiro.
        .focusable(false)
        .disabled(!session.acceptsInput || selected.isEmpty)
    }
}
