import SudokuRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct SudokuPainter {
    let state: SudokuState
    var selected: Int?
    var hint: SudokuHint?
    let cell: CGFloat

    static let written = Color(light: 0x1F5F9E, dark: 0x8FC3F5)

    private var side: Int { state.side }

    private func rect(_ i: Int) -> CGRect {
        CGRect(x: CGFloat(i % side) * cell, y: CGFloat(i / side) * cell, width: cell, height: cell)
    }

    func draw(_ context: inout GraphicsContext) {
        let grid = state.grid
        let length = cell * CGFloat(side)
        let bounds = CGRect(x: 0, y: 0, width: length, height: length)
        let corner = cell * 0.2
        var inner = context
        inner.clip(to: Path(roundedRect: bounds, cornerRadius: corner))
        inner.fill(Path(bounds), with: .color(Theme.cell))

        if state.hasDiagonals {
            for i in grid.houses.filter({ if case .diagonal = $0.kind { true } else { false } }).flatMap(\.cells) {
                inner.fill(Path(rect(i)), with: .color(Theme.ink.opacity(0.07)))
            }
        }
        if let selected, selected < state.values.count {
            for i in grid.peers[selected] { inner.fill(Path(rect(i)), with: .color(Theme.selection.opacity(0.09))) }
            let value = state.values[selected]
            if value != 0 {
                for i in state.values.indices where state.values[i] == value {
                    inner.fill(Path(rect(i)), with: .color(Theme.selection.opacity(0.22)))
                }
            }
            inner.fill(Path(rect(selected)), with: .color(Theme.selection.opacity(0.28)))
        }
        if let hint {
            for i in hint.evidence { inner.fill(Path(rect(i)), with: .color(Theme.glow.opacity(0.75))) }
        }

        lines(&inner, length, grid)

        let conflicts = state.conflicts
        for i in state.values.indices {
            if state.values[i] != 0 {
                number(&inner, i, isConflicting: conflicts.contains(i))
            } else if state.notes[i] != 0 {
                notes(&inner, i)
            }
        }

        if let hint {
            inner.stroke(Path(roundedRect: rect(hint.target).insetBy(dx: 2, dy: 2), cornerRadius: cell * 0.14),
                         with: .color(Theme.selection), lineWidth: max(2, cell * 0.06))
            for i in hint.evidence where i != hint.target {
                inner.stroke(Path(roundedRect: rect(i).insetBy(dx: 2.5, dy: 2.5), cornerRadius: cell * 0.14),
                             with: .color(Theme.selection),
                             style: StrokeStyle(lineWidth: max(1.5, cell * 0.045), dash: [cell * 0.12, cell * 0.1]))
            }
        }
        if let selected, selected < state.values.count {
            inner.stroke(Path(roundedRect: rect(selected).insetBy(dx: 1.5, dy: 1.5), cornerRadius: cell * 0.14),
                         with: .color(Theme.selection), lineWidth: max(2, cell * 0.06))
        }
        context.stroke(Path(roundedRect: bounds.insetBy(dx: 1, dy: 1), cornerRadius: corner),
                       with: .color(Theme.ink.opacity(0.55)), lineWidth: 2)
    }

    private func lines(_ context: inout GraphicsContext, _ length: CGFloat, _ grid: SudokuGrid) {
        var thin = Path(), thick = Path()
        for k in 1..<side {
            let offset = CGFloat(k) * cell
            let vertical = Path { $0.move(to: CGPoint(x: offset, y: 0)); $0.addLine(to: CGPoint(x: offset, y: length)) }
            let horizontal = Path { $0.move(to: CGPoint(x: 0, y: offset)); $0.addLine(to: CGPoint(x: length, y: offset)) }
            if k % grid.boxColumns == 0 { thick.addPath(vertical) } else { thin.addPath(vertical) }
            if k % grid.boxRows == 0 { thick.addPath(horizontal) } else { thin.addPath(horizontal) }
        }
        context.stroke(thin, with: .color(Theme.line), lineWidth: 1)
        context.stroke(thick, with: .color(Theme.ink.opacity(0.55)), lineWidth: 2)
    }

    /// O enunciado em negrito escuro; o que o jogador escreve em azul e mais leve.
    private func number(_ context: inout GraphicsContext, _ i: Int, isConflicting: Bool) {
        let isGiven = state.givens[i] != 0
        let frame = rect(i)
        let color = isConflicting ? Theme.error : isGiven ? Theme.ink : Self.written
        context.draw(
            Text(verbatim: "\(state.values[i])")
                .font(.system(size: cell * 0.56, weight: isGiven ? .bold : .regular, design: .rounded))
                .foregroundStyle(color),
            at: CGPoint(x: frame.midX, y: frame.midY))
        if isConflicting {
            // O traço avisa sem depender da cor.
            let bar = CGRect(x: frame.midX - cell * 0.2, y: frame.maxY - cell * 0.15,
                             width: cell * 0.4, height: max(2, cell * 0.055))
            context.fill(Path(roundedRect: bar, cornerRadius: bar.height / 2), with: .color(color))
        }
    }

    private func notes(_ context: inout GraphicsContext, _ i: Int) {
        let frame = rect(i)
        let columns = state.grid.boxColumns, rows = state.grid.boxRows
        for digit in state.notes[i].digits {
            let x = frame.minX + (CGFloat((digit - 1) % columns) + 0.5) * cell / CGFloat(columns)
            let y = frame.minY + (CGFloat((digit - 1) / columns) + 0.5) * cell / CGFloat(rows)
            context.draw(
                Text(verbatim: "\(digit)").font(.system(size: max(10, cell * 0.23), weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.faintInk),
                at: CGPoint(x: x, y: y))
        }
    }
}

/// Um 6 × 6 pela metade.
struct SudokuArtwork: View {
    private static let state: SudokuState = {
        let givens = [5, 0, 0, 0, 6, 0,
                      0, 6, 0, 0, 0, 3,
                      0, 0, 4, 0, 0, 0,
                      0, 0, 0, 3, 0, 0,
                      2, 0, 0, 0, 1, 0,
                      0, 1, 0, 0, 0, 4]
        return SudokuState(side: 6, givens: givens)!
    }()

    var body: some View {
        GeometryReader { proxy in
            let cell = (min(proxy.size.width, proxy.size.height) * 0.86 / 6).rounded(.down)
            Canvas { context, _ in SudokuPainter(state: Self.state, cell: cell).draw(&context) }
                .frame(width: cell * 6, height: cell * 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
