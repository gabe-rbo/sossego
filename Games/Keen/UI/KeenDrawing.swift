import KeenRules
import LatinKit
import SuiteCore
import SuiteUI
import SwiftUI

/// Onde ficam as casas.
struct KeenLayout {
    let side: Int
    let cell: CGFloat

    init(side: Int, fitting size: CGSize, maximumCell: CGFloat = GridMetrics.largestCell) {
        self.side = side
        cell = max(1, min(maximumCell, min(size.width, size.height) / CGFloat(side)).rounded(.down))
    }

    var length: CGFloat { cell * CGFloat(side) }

    func rect(_ index: Int) -> CGRect {
        CGRect(x: CGFloat(index % side) * cell, y: CGFloat(index / side) * cell, width: cell, height: cell)
    }

    func cell(at point: CGPoint) -> Int? {
        guard CGRect(x: 0, y: 0, width: length, height: length).contains(point) else { return nil }
        return min(side - 1, Int(point.y / cell)) * side + min(side - 1, Int(point.x / cell))
    }
}

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct KeenPainter {
    let state: KeenState
    let layout: KeenLayout
    var selected: Int?
    var hint: LatinHint?

    private static let written = Color(light: 0x1F5F9E, dark: 0x8FC3F5)
    private static let settled = Color(light: 0xE4F0E1, dark: 0x2D3F30)

    private var side: Int { state.board.side }
    private var cell: CGFloat { layout.cell }

    func draw(_ context: inout GraphicsContext) {
        let bounds = CGRect(x: 0, y: 0, width: layout.length, height: layout.length)
        let corner = cell * 0.16
        var inner = context
        inner.clip(to: Path(roundedRect: bounds, cornerRadius: corner))
        inner.fill(Path(bounds), with: .color(Theme.cell))

        let conflicts = state.entries.conflicts
        for (index, cage) in state.board.cages.enumerated()
        where state.status(ofCage: index) == .satisfied && conflicts.isDisjoint(with: cage.cells) {
            for cell in cage.cells { inner.fill(Path(layout.rect(cell)), with: .color(Self.settled)) }
        }
        if let selected, selected < side * side {
            for peer in LatinPuzzle.peers(of: selected, side: side) {
                inner.fill(Path(layout.rect(peer)), with: .color(Theme.selection.opacity(0.09)))
            }
            inner.fill(Path(layout.rect(selected)), with: .color(Theme.selection.opacity(0.28)))
        }
        if let hint {
            for index in hint.evidence { inner.fill(Path(layout.rect(index)), with: .color(Theme.glow.opacity(0.75))) }
        }
        fences(&inner)
        for index in state.entries.values.indices {
            if state.entries.values[index] != 0 {
                number(&inner, index, isConflicting: conflicts.contains(index))
            } else {
                notes(&inner, index)
            }
        }
        for index in state.board.cages.indices { clue(&inner, index) }
        marks(&inner)
        context.stroke(Path(roundedRect: bounds.insetBy(dx: 1.25, dy: 1.25), cornerRadius: corner),
                       with: .color(Theme.ink), lineWidth: 2.5)
    }

    /// Linha fina dentro do cercado, grossa entre cercados.
    private func fences(_ context: inout GraphicsContext) {
        var thin = Path(), thick = Path()
        for index in state.entries.values.indices {
            let frame = layout.rect(index), cage = state.board.cageIndex[index]
            func trace(_ other: Int, _ from: CGPoint) {
                let path = Path { $0.move(to: from); $0.addLine(to: CGPoint(x: frame.maxX, y: frame.maxY)) }
                if state.board.cageIndex[other] == cage { thin.addPath(path) } else { thick.addPath(path) }
            }
            if index % side < side - 1 { trace(index + 1, CGPoint(x: frame.maxX, y: frame.minY)) }
            if index / side < side - 1 { trace(index + side, CGPoint(x: frame.minX, y: frame.maxY)) }
        }
        context.stroke(thin, with: .color(Theme.line), lineWidth: 1)
        context.stroke(thick, with: .color(Theme.ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    private func number(_ context: inout GraphicsContext, _ index: Int, isConflicting: Bool) {
        let frame = layout.rect(index)
        let color = isConflicting ? Theme.error : Self.written
        context.draw(
            Text(verbatim: "\(state.entries.values[index])")
                .font(.system(size: cell * 0.48, weight: .medium, design: .rounded)).foregroundStyle(color),
            at: CGPoint(x: frame.midX, y: frame.midY + cell * 0.1))
        if isConflicting { bar(&context, center: CGPoint(x: frame.midX, y: frame.maxY - cell * 0.09), width: cell * 0.36, color) }
    }

    /// O traço avisa sem depender da cor.
    private func bar(_ context: inout GraphicsContext, center: CGPoint, width: CGFloat, _ color: Color) {
        let height = max(2, cell * 0.045)
        let frame = CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
        context.fill(Path(roundedRect: frame, cornerRadius: height / 2), with: .color(color))
    }

    /// Ficam abaixo da conta, que ocupa o alto da casa.
    private func notes(_ context: inout GraphicsContext, _ index: Int) {
        let frame = layout.rect(index)
        let columns = side > 4 ? 3 : 2
        let rows = (side + columns - 1) / columns
        for digit in state.entries.notes[index].digits {
            let x = frame.minX + cell * (0.08 + 0.84 * (CGFloat((digit - 1) % columns) + 0.5) / CGFloat(columns))
            let y = frame.minY + cell * (0.3 + 0.67 * (CGFloat((digit - 1) / columns) + 0.5) / CGFloat(rows))
            context.draw(
                Text(verbatim: "\(digit)").font(.system(size: max(10, cell * 0.2), weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.7)),
                at: CGPoint(x: x, y: y))
        }
    }

    private func clue(_ context: inout GraphicsContext, _ index: Int) {
        let cage = state.board.cages[index], frame = layout.rect(cage.cells[0])
        let isWrong = state.status(ofCage: index) == .wrong
        let text = context.resolve(
            Text(verbatim: cage.label)
                .font(.system(size: max(10, cell * 0.23), weight: .bold, design: .rounded))
                .foregroundStyle(isWrong ? Theme.error : Theme.ink))
        let origin = CGPoint(x: frame.minX + cell * 0.09, y: frame.minY + cell * 0.05)
        context.draw(text, at: origin, anchor: .topLeading)
        if isWrong {
            let size = text.measure(in: frame.size)
            bar(&context, center: CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height), width: size.width, Theme.error)
        }
    }

    /// Contorno cheio nas casas que mudam, tracejado nas que justificam, e a casa escolhida.
    private func marks(_ context: inout GraphicsContext) {
        func outline(_ index: Int) -> Path {
            Path(roundedRect: layout.rect(index).insetBy(dx: 2.5, dy: 2.5), cornerRadius: cell * 0.14)
        }
        let width = max(2, cell * 0.05)
        if let hint {
            for index in hint.targets { context.stroke(outline(index), with: .color(Theme.selection), lineWidth: width) }
            for index in hint.evidence where !hint.targets.contains(index) {
                context.stroke(outline(index), with: .color(Theme.selection),
                               style: StrokeStyle(lineWidth: max(1.5, cell * 0.035), dash: [cell * 0.12, cell * 0.1]))
            }
        } else if let selected, selected < side * side {
            context.stroke(outline(selected), with: .color(Theme.selection), lineWidth: width)
        }
    }
}

/// Um 4 × 4 pela metade.
struct KeenArtwork: View {
    private static let state: KeenState = {
        let board = KeenBoard(rows: ["AABB", "CDDB", "CEFF", "EEGG"], clues: ["2/", "9+", "12*", "3-", "6*", "2/", "7+"])!
        return KeenState(board: board, values: [
            2, 1, 0, 3,
            3, 4, 1, 0,
            4, 3, 2, 1,
            1, 0, 3, 4,
        ])!
    }()

    var body: some View {
        GeometryReader { proxy in
            let layout = KeenLayout(side: 4, fitting: CGSize(width: proxy.size.width * 0.84, height: proxy.size.height * 0.84))
            Canvas { context, _ in KeenPainter(state: Self.state, layout: layout).draw(&context) }
                .frame(width: layout.length, height: layout.length)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
