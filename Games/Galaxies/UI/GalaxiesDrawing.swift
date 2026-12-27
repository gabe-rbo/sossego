import GalaxiesRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca.
struct GalaxiesPainter {
    let state: GalaxiesState
    let analysis: GalaxiesAnalysis
    var hint: GalaxiesHint?
    /// Casas do gesto em andamento e a galáxia que vão receber; `nil` para soltar.
    var preview: (galaxy: Int?, cells: Set<GridPoint>)?
    /// A galáxia que recebe os próximos cliques.
    var held: Int?

    private static let tints: [Color] = [
        Color(light: 0xD5E4F3, dark: 0x2F4A63), Color(light: 0xF6E3C5, dark: 0x5E4A2A),
        Color(light: 0xD8EBD3, dark: 0x35543B), Color(light: 0xF3D6DC, dark: 0x603B45),
        Color(light: 0xE2DAF2, dark: 0x494064), Color(light: 0xD0ECEA, dark: 0x2A5553),
    ]

    /// Uma cor por galáxia, diferente das que têm o ponto por perto. A cor só ajuda: quem separa é o contorno.
    static func tints(for board: GalaxiesBoard) -> [Color] {
        var chosen: [Int] = []
        for (galaxy, dot) in board.dots.enumerated() {
            var crowding = Array(repeating: 0.0, count: tints.count)
            for (other, tint) in chosen.enumerated() {
                let gap = board.dots[other]
                crowding[tint] += 1 / Double((gap.row - dot.row) * (gap.row - dot.row)
                    + (gap.column - dot.column) * (gap.column - dot.column))
            }
            // Começar por uma cor diferente a cada galáxia evita que uma só domine o tabuleiro.
            chosen.append(tints.indices.map { ($0 + galaxy) % tints.count }.min { crowding[$0] < crowding[$1] }!)
        }
        return chosen.map { tints[$0] }
    }

    private func owner(_ cell: GridPoint) -> Int? {
        if let preview, preview.cells.contains(cell) { return preview.galaxy }
        return state[cell]
    }

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let size = state.board.size
        let side = metrics.cell
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        let frame = Path(roundedRect: bounds.insetBy(dx: 1, dy: 1), cornerRadius: min(10, side * 0.2))
        context.fill(frame, with: .color(Theme.cell))
        var inside = context
        inside.clip(to: frame)

        let tints = Self.tints(for: state.board)
        for cell in size.points {
            if let galaxy = owner(cell) { inside.fill(Path(metrics.rect(cell)), with: .color(tints[galaxy])) }
        }
        lines(&inside, metrics)
        for cell in analysis.strandedCells { stranded(&inside, metrics.rect(cell)) }
        if let hint { highlight(&inside, hint, metrics) }
        context.stroke(frame, with: .color(Theme.ink), lineWidth: max(2, side * 0.05))
        for galaxy in state.board.dots.indices { dot(&context, galaxy, side) }
    }

    /// A grade fina, os limites entre galáxias e o contorno mais leve de quem ainda pode crescer.
    private func lines(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let side = metrics.cell
        var (thin, open, closed) = (Path(), Path(), Path())
        for cell in state.board.size.points {
            let rect = metrics.rect(cell)
            for direction in [GridDirection.right, .down] {
                let other = cell.moved(direction)
                guard state.board.size.contains(other) else { continue }
                let (a, b) = (owner(cell), owner(other))
                func trace(_ path: inout Path) {
                    path.move(to: direction == .right ? CGPoint(x: rect.maxX, y: rect.minY) : CGPoint(x: rect.minX, y: rect.maxY))
                    path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                }
                if a == b { trace(&thin) } else if a == nil || b == nil { trace(&open) } else { trace(&closed) }
            }
        }
        context.stroke(thin, with: .color(Theme.line.opacity(0.75)), lineWidth: 1)
        context.stroke(open, with: .color(Theme.faintInk), style: StrokeStyle(lineWidth: max(1.5, side * 0.035), lineCap: .round))
        context.stroke(closed, with: .color(Theme.ink), style: StrokeStyle(lineWidth: max(2, side * 0.07), lineCap: .round))
    }

    private func position(of dot: GridPoint, _ side: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(dot.column) + 1) / 2 * side, y: (CGFloat(dot.row) + 1) / 2 * side)
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    /// Vazado enquanto a galáxia está em aberto, cheio quando ela se fecha.
    private func dot(_ context: inout GraphicsContext, _ galaxy: Int, _ side: CGFloat) {
        let center = position(of: state.board.dots[galaxy], side)
        let disc = circle(center, side * 0.15)
        context.fill(disc, with: .color(analysis.closedGalaxies.contains(galaxy) ? Theme.ink : Theme.cell))
        context.stroke(disc, with: .color(Theme.ink), lineWidth: max(1.5, side * 0.05))

        let ring = circle(center, side * 0.28)
        let width = max(2, side * 0.06)
        if let hint {
            if galaxy == hint.galaxy {
                context.stroke(ring, with: .color(Theme.selection), lineWidth: width)
            } else if hint.absurdity == .split(galaxy) {
                context.stroke(ring, with: .color(Theme.selection), style: StrokeStyle(
                    lineWidth: width, lineCap: .round, dash: [side * 0.1, side * 0.1]))
            }
        } else if galaxy == held {
            context.stroke(ring, with: .color(Theme.selection), lineWidth: width)
        }
    }

    /// Um × marca a casa sem caminho até o ponto.
    private func stranded(_ context: inout GraphicsContext, _ rect: CGRect) {
        let mark = rect.insetBy(dx: rect.width * 0.3, dy: rect.width * 0.3)
        var path = Path()
        path.move(to: mark.origin)
        path.addLine(to: CGPoint(x: mark.maxX, y: mark.maxY))
        path.move(to: CGPoint(x: mark.maxX, y: mark.minY))
        path.addLine(to: CGPoint(x: mark.minX, y: mark.maxY))
        context.stroke(path, with: .color(Theme.error), style: StrokeStyle(lineWidth: max(2, rect.width * 0.08), lineCap: .round))
    }

    /// Borda cheia nas casas da jogada; tracejada na casa que ficaria sem galáxia.
    private func highlight(_ context: inout GraphicsContext, _ hint: GalaxiesHint, _ metrics: GridMetrics) {
        let side = metrics.cell
        func outline(_ cell: GridPoint, inset: CGFloat) -> Path {
            Path(roundedRect: metrics.rect(cell).insetBy(dx: inset, dy: inset), cornerRadius: side * 0.16)
        }
        var targets = Set(hint.move.cells)
        // Um engano sai do tabuleiro com o par dele.
        if hint.galaxy == nil {
            for cell in hint.move.cells {
                if let galaxy = state[cell] { targets.insert(state.board.mirror(cell, in: galaxy)) }
            }
        }
        for cell in targets {
            let path = outline(cell, inset: 3)
            context.fill(path, with: .color(Theme.selection.opacity(0.3)))
            context.stroke(path, with: .color(Theme.selection), lineWidth: 2)
        }
        if case .orphan(let cell) = hint.absurdity {
            context.stroke(
                outline(cell, inset: targets.contains(cell) ? side * 0.15 : 3), with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.05), lineCap: .round, dash: [side * 0.14, side * 0.12]))
        }
    }
}

/// Um tabuleiro pequeno já resolvido.
struct GalaxiesArtwork: View {
    private static let state: GalaxiesState = {
        let board = GalaxiesBoard(rows: [
            "....o....", ".........", ".........", "......o..", "o...o...o", "..o......", ".........", ".........", "....o....",
        ])!
        return GalaxiesState(board: board, owners: [
            2, 0, 0, 0, 4,
            2, 3, 3, 1, 4,
            2, 5, 3, 1, 4,
            2, 5, 3, 3, 4,
            2, 6, 6, 6, 4,
        ])!
    }()
    private static let analysis = GalaxiesAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.84, height: proxy.size.height * 0.84),
                maximumCell: 64)
            Canvas { context, _ in
                GalaxiesPainter(state: Self.state, analysis: Self.analysis).draw(&context, metrics)
            }
            .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
