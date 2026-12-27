import PalisadeRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca.
///
/// `GridMetrics` mede os cantos: o canto (r, c) fica no centro da casa (r, c) da grade de desenho.
struct PalisadePainter {
    let state: PalisadeState
    let analysis: PalisadeAnalysis
    var hint: PalisadeHint?
    /// Como os traços do desenho em andamento vão ficar.
    var preview: [PalisadeMove.Change] = []

    private static let fence = Color(light: 0x7A5230, dark: 0xD9A066)
    /// Tons das regiões prontas. Vizinhas podem repetir: quem as separa é a cerca.
    private static let grounds = [
        Color(light: 0xD5E7CB, dark: 0x3B4D38), Color(light: 0xF1E3BF, dark: 0x514629), Color(light: 0xCFE2EC, dark: 0x30465A),
        Color(light: 0xEED6CC, dark: 0x54403A), Color(light: 0xDDD6EC, dark: 0x433D58),
    ]

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board
        let side = metrics.cell
        func rect(_ cell: GridPoint) -> CGRect {
            let middle = center(of: cell, metrics)
            return CGRect(x: middle.x - side / 2, y: middle.y - side / 2, width: side, height: side)
        }
        let ground = CGRect(x: side / 2, y: side / 2, width: side * CGFloat(board.size.columns), height: side * CGFloat(board.size.rows))
        context.fill(Path(ground), with: .color(Theme.cell))
        for area in analysis.finishedAreas {
            // A cor sai da primeira casa, para não mudar quando outra região fica pronta.
            let first = area.min()!
            let color = Self.grounds[(first.row * 2 + first.column) % Self.grounds.count]
            for cell in area { context.fill(Path(rect(cell)), with: .color(color)) }
        }
        for area in analysis.wrongAreas {
            var stripes = Path()
            for cell in area {
                let place = rect(cell)
                context.fill(Path(place), with: .color(Theme.error.opacity(0.16)))
                // As listras avisam sem depender da cor.
                for step in [0.25, 0.75] {
                    stripes.move(to: CGPoint(x: place.minX + side * step, y: place.minY))
                    stripes.addLine(to: CGPoint(x: place.minX, y: place.minY + side * step))
                    stripes.move(to: CGPoint(x: place.maxX, y: place.minY + side * step))
                    stripes.addLine(to: CGPoint(x: place.minX + side * step, y: place.maxY))
                }
            }
            context.stroke(stripes, with: .color(Theme.error.opacity(0.35)), lineWidth: 1)
        }
        for cell in hint?.area ?? [] { context.fill(Path(rect(cell)), with: .color(Theme.glow.opacity(0.7))) }

        // A guia some entre casas anotadas como juntas e dentro das regiões prontas: as casas viram uma coisa só.
        let finished = analysis.finishedAreas.reduce(into: Set()) { $0.formUnion($1) }
        var guides = Path()
        for edge in 0..<board.edgeCount where state.marks[edge] == .empty {
            if let (first, _) = board.cells(beside: edge), !finished.contains(first) { add(edge, to: &guides, metrics) }
        }
        context.stroke(guides, with: .color(Theme.faintInk.opacity(0.65)), lineWidth: 1)

        // Faixas por baixo das marcas: a da dica e a da prévia.
        var bands = Path()
        for change in (hint?.move.changes ?? []) + preview { add(change.edge, to: &bands, metrics) }
        context.stroke(
            bands, with: .color(Theme.selection.opacity(0.25)),
            style: StrokeStyle(lineWidth: side * 0.34, lineCap: .round, lineJoin: .round))

        for point in board.corners.points where !analysis.isSolved {
            context.fill(circle(metrics.center(point), max(1.5, side * 0.05)), with: .color(Theme.faintInk))
        }

        // A prévia e a dica mostram o traço como vai ficar. Quando o resultado é vazio, o que será tirado
        // continua à vista dentro da faixa.
        let previewed = Set(preview.map(\.edge))
        let replaced = Set(((hint?.move.changes ?? []) + preview).filter { $0.mark != .empty }.map(\.edge))
        let marks = state.marks.indices.filter { !replaced.contains($0) }
        fences(marks.filter { state.marks[$0] == .fence }, color: Self.fence, &context, metrics)
        for change in preview { draw(change, color: Theme.selection.opacity(0.65), &context, metrics) }
        for change in hint?.move.changes ?? [] where !previewed.contains(change.edge) {
            draw(change, color: Theme.selection, &context, metrics)
        }

        for cell in board.size.points {
            guard let clue = board.clue(at: cell) else { continue }
            number(clue, analysis.clues[cell], center(of: cell, metrics), side, &context)
        }
        if let clue = hint?.clue {
            context.stroke(
                circle(center(of: clue, metrics), side * 0.36), with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.06), lineCap: .round, dash: [side * 0.09, side * 0.13]))
        }
    }

    /// O centro de uma casa do quebra-cabeça fica na quina entre quatro casas da grade de desenho.
    private func center(of cell: GridPoint, _ metrics: GridMetrics) -> CGPoint {
        let corner = metrics.center(cell)
        return CGPoint(x: corner.x + metrics.cell / 2, y: corner.y + metrics.cell / 2)
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func add(_ edge: Int, to path: inout Path, _ metrics: GridMetrics) {
        let (a, b) = state.board.ends(of: edge)
        path.move(to: metrics.center(a))
        path.addLine(to: metrics.center(b))
    }

    private func fences(_ edges: [Int], color: Color, _ context: inout GraphicsContext, _ metrics: GridMetrics) {
        var path = Path()
        for edge in edges { add(edge, to: &path, metrics) }
        context.stroke(
            path, with: .color(color),
            style: StrokeStyle(lineWidth: max(2, metrics.cell * 0.13), lineCap: .round, lineJoin: .round))
    }

    /// Um tracinho que atravessa o traço e liga as duas casas, para a dica e a prévia.
    private func link(_ edge: Int, color: Color, _ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let side = metrics.cell
        let (a, b) = state.board.ends(of: edge)
        let (start, end) = (metrics.center(a), metrics.center(b))
        let middle = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        let arm = side * 0.12
        let (dx, dy) = state.board.isHorizontal(edge) ? (0, arm) : (arm, 0)
        var path = Path()
        path.move(to: CGPoint(x: middle.x - dx, y: middle.y - dy))
        path.addLine(to: CGPoint(x: middle.x + dx, y: middle.y + dy))
        context.stroke(
            path, with: .color(color), style: StrokeStyle(lineWidth: max(1.5, side * 0.06), lineCap: .round))
    }

    private func draw(
        _ change: PalisadeMove.Change, color: Color, _ context: inout GraphicsContext, _ metrics: GridMetrics
    ) {
        switch change.mark {
        case .empty: break
        case .fence: fences([change.edge], color: color, &context, metrics)
        case .open: link(change.edge, color: color, &context, metrics)
        }
    }

    private func number(
        _ clue: Int, _ status: PalisadeAnalysis.ClueStatus?, _ center: CGPoint, _ side: CGFloat,
        _ context: inout GraphicsContext
    ) {
        let isViolated = status?.isViolated == true
        let color = isViolated ? Theme.error : status == .satisfied ? Theme.faintInk : Theme.ink
        context.draw(
            Text(verbatim: "\(clue)").font(.system(size: side * 0.54, weight: .semibold, design: .rounded))
                .foregroundStyle(color),
            at: CGPoint(x: center.x, y: center.y - (isViolated ? side * 0.04 : 0)))
        if isViolated {
            // O sublinhado avisa sem depender da cor.
            let underline = CGRect(x: center.x - side * 0.14, y: center.y + side * 0.23,
                                   width: side * 0.28, height: max(1.5, side * 0.05))
            context.fill(Path(roundedRect: underline, cornerRadius: underline.height / 2), with: .color(color))
        }
    }
}

/// Um terreno pequeno, quase todo dividido.
struct PalisadeArtwork: View {
    private static let state: PalisadeState = {
        // As cercas são as fronteiras entre letras, e os números saem delas.
        let regions = ["AABBB", "AACBB", "ACCCD", "EECDD", "EEEDD"].map(Array.init)
        let shown = ["#..#.", ".#.#.", "#.#.#", ".#.#.", ".#..#"].map { $0.map { $0 == "#" } }
        let size = GridSize(rows: 5, columns: 5)
        let blank = PalisadeBoard(size: size, regionSize: 5, clues: Array(repeating: nil, count: size.count))!
        func isFence(_ edge: Int) -> Bool {
            blank.cells(beside: edge).map { regions[$0.0.row][$0.0.column] != regions[$0.1.row][$0.1.column] } ?? true
        }
        let clues = size.points.map { cell in shown[cell.row][cell.column] ? blank.edges(around: cell).count(where: isFence) : nil }
        // Falta separar as duas últimas regiões.
        let marks = (0..<blank.edgeCount).map { edge -> PalisadeMark in
            let letters = blank.cells(beside: edge).map { Set([regions[$0.0.row][$0.0.column], regions[$0.1.row][$0.1.column]]) }
            return isFence(edge) && letters != ["D", "E"] ? .fence : .empty
        }
        return PalisadeState(board: PalisadeBoard(size: size, regionSize: 5, clues: clues)!, marks: marks)!
    }()
    private static let analysis = PalisadeAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.corners,
                fitting: CGSize(width: proxy.size.width * 0.96, height: proxy.size.height * 0.96),
                maximumCell: 64)
            let painter = PalisadePainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
