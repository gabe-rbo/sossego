import MagnetsRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct MagnetsPainter {
    let state: MagnetsState
    let analysis: MagnetsAnalysis
    var hint: MagnetsHint?
    /// O que o arrasto em andamento vai mudar.
    var preview: [MagnetsMove.Change] = []

    private static let plus = Color(light: 0xCF4B45, dark: 0xD9605A)
    private static let minus = Color(light: 0x3B6FB6, dark: 0x4D83CC)
    private static let plusInk = Color(light: 0xB93A35, dark: 0xF08C86)
    private static let minusInk = Color(light: 0x2F62A8, dark: 0x8DB6EE)
    private static let neutral = Color(light: 0xD5D8DA, dark: 0x454A50)
    private static let neutralInk = Color(light: 0x9AA0A5, dark: 0x7C838A)
    private static let sign = Color(light: 0xFFFFFF, dark: 0xFFFFFF)

    /// O tabuleiro e mais duas linhas e duas colunas para os números: primeiro os `+`, depois os `−`.
    static func grid(of board: MagnetsBoard) -> GridSize { GridSize(rows: board.size.rows + 2, columns: board.size.columns + 2) }

    /// A conta que fica neste lugar da grade.
    static func clue(at point: GridPoint, on board: MagnetsBoard) -> (line: Int, pole: MagnetsPole)? {
        if point.row < board.size.rows, let pole = MagnetsPole(rawValue: point.column - board.size.columns) { return (point.row, pole) }
        if point.column < board.size.columns, let pole = MagnetsPole(rawValue: point.row - board.size.rows) {
            return (board.size.rows + point.column, pole)
        }
        return nil
    }

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board, side = metrics.cell, thick = max(2, side * 0.06)
        func rect(_ cell: Int) -> CGRect { metrics.rect(board.size.point(cell)) }
        func outline(_ tile: MagnetsBoard.Tile, _ inset: CGFloat) -> Path {
            Path(roundedRect: rect(tile.first).union(rect(tile.second)).insetBy(dx: side * inset, dy: side * inset), cornerRadius: side * 0.2)
        }
        let previewed = Dictionary(uniqueKeysWithValues: preview.map { ($0.tile, $0.mark) })
        let hinted = Dictionary(uniqueKeysWithValues: (hint?.move.changes ?? []).map { ($0.tile, $0.mark) })
        let tint = hint?.reason == .mistake ? Theme.error : Theme.selection

        for (index, tile) in board.tiles.enumerated() {
            // A dica mostra a peça como vai ficar; o que ela manda apagar continua à vista.
            let mark = hinted[index].flatMap { $0 == .empty ? nil : $0 } ?? previewed[index] ?? state.marks[index]
            let shape = outline(tile, 0.045)
            var inner = context
            inner.clip(to: shape)
            for cell in tile.cells {
                let color = switch mark.pole(isFirst: cell == tile.first) {
                case .plus: Self.plus
                case .minus: Self.minus
                case nil: mark == .neutral ? Self.neutral : Theme.cell
                }
                inner.fill(Path(rect(cell)), with: .color(color))
            }
            context.stroke(shape, with: .color(mark.isDecided ? .clear : Theme.line), lineWidth: 1)
            for cell in tile.cells { symbol(mark, isFirst: cell == tile.first, rect(cell), &context) }
            if hinted[index] != nil { context.stroke(outline(tile, 0.02), with: .color(tint), lineWidth: thick * 1.3) }
        }

        // Polos que não podem ficar ganham um contorno por dentro, para não depender da cor.
        for cell in analysis.touching {
            let frame = Path(roundedRect: rect(cell).insetBy(dx: side * 0.13, dy: side * 0.13), cornerRadius: side * 0.12)
            context.stroke(frame, with: .color(Self.sign), style: StrokeStyle(lineWidth: thick * 0.8, dash: [side * 0.12, side * 0.08]))
        }
        for cell in hint?.evidence ?? [] {
            context.stroke(
                Path(roundedRect: rect(cell).insetBy(dx: side * 0.02, dy: side * 0.02), cornerRadius: side * 0.2),
                with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: thick, lineCap: .round, dash: [side * 0.1, side * 0.14]))
        }

        for point in Self.grid(of: board).points {
            let center = metrics.center(point)
            if let (line, pole) = Self.clue(at: point, on: board) {
                number(line, pole, center, side, &context)
            } else if point.row - board.size.rows == point.column - board.size.columns,
                      let pole = MagnetsPole(rawValue: point.row - board.size.rows) {
                // Na diagonal do canto, o sinal de cada fila de números.
                sign(pole, center, side * 0.13, pole == .plus ? Self.plusInk : Self.minusInk, &context)
            }
        }
    }

    // MARK: Partes

    private func number(_ line: Int, _ pole: MagnetsPole, _ center: CGPoint, _ side: CGFloat, _ context: inout GraphicsContext) {
        if let clue = state.board.clue(ofLine: line, pole) {
            let status = analysis.status(ofLine: line, pole)
            let color = status.isViolated ? Theme.error : status == .satisfied ? Theme.faintInk : pole == .plus ? Self.plusInk : Self.minusInk
            // O sublinhado avisa do erro sem depender da cor.
            context.draw(
                Text(verbatim: "\(clue)")
                    .font(.system(size: side * 0.42, weight: status == .satisfied ? .medium : .semibold, design: .rounded))
                    .underline(status.isViolated).foregroundStyle(color),
                at: center)
        }
        if let hint, hint.lines.contains(line), hint.pole == nil || hint.pole == pole {
            let radius = side * 0.36
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.06), lineCap: .round, dash: [side * 0.09, side * 0.13]))
        }
    }

    private func sign(_ pole: MagnetsPole, _ center: CGPoint, _ arm: CGFloat, _ color: Color, _ context: inout GraphicsContext) {
        var path = Path()
        path.move(to: CGPoint(x: center.x - arm, y: center.y))
        path.addLine(to: CGPoint(x: center.x + arm, y: center.y))
        if pole == .plus {
            path.move(to: CGPoint(x: center.x, y: center.y - arm))
            path.addLine(to: CGPoint(x: center.x, y: center.y + arm))
        }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: arm * 0.5, lineCap: .round))
    }

    private func symbol(_ mark: MagnetsMark, isFirst: Bool, _ rect: CGRect, _ context: inout GraphicsContext) {
        let side = rect.width, center = CGPoint(x: rect.midX, y: rect.midY)
        if let pole = mark.pole(isFirst: isFirst) { return sign(pole, center, side * 0.18, Self.sign, &context) }
        switch mark {
        case .neutral:
            let arm = side * 0.09
            var path = Path()
            for slope in [-1.0, 1.0] {
                path.move(to: CGPoint(x: center.x - arm, y: center.y - arm * slope))
                path.addLine(to: CGPoint(x: center.x + arm, y: center.y + arm * slope))
            }
            context.stroke(path, with: .color(Self.neutralInk), style: StrokeStyle(lineWidth: max(1.2, side * 0.045), lineCap: .round))
        case .charged:
            // Um + sobre um −: há um polo aqui, falta saber qual.
            let arm = side * 0.1
            sign(.plus, CGPoint(x: center.x, y: center.y - arm * 0.6), arm, Theme.ink, &context)
            sign(.minus, CGPoint(x: center.x, y: center.y + arm * 1.3), arm, Theme.ink, &context)
        case .empty, .forward, .backward:
            break
        }
    }
}

/// Um tabuleiro pequeno, quase completo.
struct MagnetsArtwork: View {
    private static let state = MagnetsState(
        board: MagnetsBoard(
            rows: ["<>^^", "^^vv", "vv<>", "<><>"], plus: [1, 2, 1, 2, 2, 1, 2, 1], minus: [2, 0, 2, 2, 2, 1, 2, 1])!, marks: Array("--x+x-?.").compactMap(MagnetsMark.init))!
    private static let analysis = MagnetsAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: MagnetsPainter.grid(of: Self.state.board),
                fitting: CGSize(width: proxy.size.width * 0.96, height: proxy.size.height * 0.96),
                maximumCell: 64)
            let painter = MagnetsPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
