import MapRules
import SuiteCore
import SuiteUI
import SwiftUI

extension MapColor {
    var paint: Color {
        switch self {
        case .first: Color(light: 0xDD8A72, dark: 0xB0604A)
        case .second: Color(light: 0xEFCF78, dark: 0xBF9A45)
        case .third: Color(light: 0x97BF8A, dark: 0x5F8F5A)
        case .fourth: Color(light: 0x8DB4D8, dark: 0x4D7BA8)
        }
    }

    /// Cada cor tem também uma forma, para quem não as distingue bem.
    func shape(center: CGPoint, radius: CGFloat) -> Path {
        func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
            var path = Path()
            path.addLines(points.map { CGPoint(x: center.x + $0.0 * radius, y: center.y + $0.1 * radius) })
            path.closeSubpath()
            return path
        }
        return switch self {
        case .first: Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        case .second: polygon([(0, -1.1), (1.05, 0.75), (-1.05, 0.75)])
        case .third: polygon([(-0.88, -0.88), (0.88, -0.88), (0.88, 0.88), (-0.88, 0.88)])
        case .fourth: polygon([(0, -1.25), (1.0, 0), (0, 1.25), (-1.0, 0)])
        }
    }
}

/// O mapa medido para o espaço disponível.
struct MapLayout {
    let board: MapBoard
    let outline: MapOutline
    /// Lado de um quadradinho do papel, em pontos.
    let unit: CGFloat
    /// Folga em volta do papel, para a moldura não ser cortada.
    private static let margin: CGFloat = 2

    init(board: MapBoard, outline: MapOutline, fitting available: CGSize) {
        self.board = board
        self.outline = outline
        let width = available.width - 2 * Self.margin, height = available.height - 2 * Self.margin
        unit = max(1, min(GridMetrics.largestCell, width / CGFloat(board.size.columns), height / CGFloat(board.size.rows)))
    }

    var size: CGSize {
        CGSize(
            width: unit * CGFloat(board.size.columns) + 2 * Self.margin,
            height: unit * CGFloat(board.size.rows) + 2 * Self.margin)
    }

    func point(_ p: MapPoint) -> CGPoint { CGPoint(x: p.x * unit + Self.margin, y: p.y * unit + Self.margin) }

    func path(_ region: Int) -> Path {
        var path = Path()
        for ring in outline.rings[region] {
            path.addLines(ring.map(point))
            path.closeSubpath()
        }
        return path
    }

    func region(at location: CGPoint) -> Int? {
        (0..<board.regionCount).first { path($0).contains(location, eoFill: true) }
    }

    func center(_ region: Int) -> CGPoint { point(outline.centers[region].point) }
    /// Quanto cabe em volta do centro, até um tamanho confortável.
    func room(_ region: Int) -> CGFloat { min(unit * outline.centers[region].room, max(26, unit * 0.5)) }
}

struct MapPainter {
    let state: MapState
    let layout: MapLayout
    var showsShapes = false
    var cursor: Int?
    var hint: MapHint?

    func draw(_ context: inout GraphicsContext) {
        let regions = 0..<state.board.regionCount
        for region in regions {
            let color = state.colors[region]?.paint ?? Theme.cell
            let path = layout.path(region)
            context.fill(path, with: .color(color), style: FillStyle(eoFill: true))
            // Um traço da mesma cor fecha a emenda entre regiões vizinhas.
            context.stroke(path, with: .color(color), lineWidth: 0.5)
        }
        borders(&context)
        for region in regions { content(region, &context) }
        marks(&context)
    }

    private func borders(_ context: inout GraphicsContext) {
        let clashes = state.clashes
        var inner = Path(), outer = Path(), wrong = Path()
        for border in layout.outline.borders {
            let regions = border.regions.compactMap(\.self)
            let line = border.points.map(layout.point)
            if regions.count < 2 {
                outer.addLines(line)
            } else {
                inner.addLines(line)
                if regions.allSatisfy(clashes.contains), state.colors[regions[0]] == state.colors[regions[1]] { wrong.addLines(line) }
            }
        }
        func stroke(_ path: Path, _ color: Color, _ width: CGFloat, dash: [CGFloat] = []) {
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
        }
        stroke(inner, Color(light: 0x3E4650, dark: 0xA3AAB3), 1.8)
        stroke(outer, Color(light: 0x3E4650, dark: 0xA3AAB3), 2.4)
        // A fronteira entre duas cores iguais fica grossa e tracejada por dentro: não depende só do vermelho.
        stroke(wrong, Color(light: 0xB3261E, dark: 0xFFB4AB), 6)
        stroke(wrong, Color(light: 0xFFFFFF, dark: 0x1B1D20), 2, dash: [5, 6])
    }

    private func content(_ region: Int, _ context: inout GraphicsContext) {
        let center = layout.center(region), room = layout.room(region)
        let ink = Color(light: 0x2A3037, dark: 0x101216)
        if let color = state.colors[region] {
            let isPrinted = state.board.givens[region] != nil
            if showsShapes {
                let shape = color.shape(center: center, radius: room * 0.36)
                if isPrinted { context.fill(shape, with: .color(ink.opacity(0.75))) }
                else { context.stroke(shape, with: .color(ink.opacity(0.75)), lineWidth: 1.6) }
            } else if isPrinted {
                context.fill(MapColor.first.shape(center: center, radius: max(2, room * 0.16)), with: .color(ink.opacity(0.7)))
            }
        } else {
            notes(shownNotes(region), at: center, room: room, &context)
        }
    }

    /// Nas regiões da dica, o que ela vai anotar.
    private func shownNotes(_ region: Int) -> MapColors {
        switch hint?.move {
        case .paint(region, _): []
        case .setNotes(let changes): changes.first { $0.region == region }?.colors ?? state.notes[region]
        default: state.notes[region]
        }
    }

    /// As anotações ficam sempre no mesmo canto: cor e lugar dizem a mesma coisa.
    private func notes(_ colors: MapColors, at center: CGPoint, room: CGFloat, _ context: inout GraphicsContext) {
        let step = room * 0.36, radius = room * 0.24
        for color in colors.colors {
            let place = CGPoint(
                x: center.x + (color.rawValue % 2 == 0 ? -step : step), y: center.y + (color.rawValue < 2 ? -step : step))
            let shape = color.shape(center: place, radius: radius)
            context.fill(shape, with: .color(color.paint))
            context.stroke(shape, with: .color(Theme.ink.opacity(0.55)), lineWidth: 0.8)
        }
    }

    private func marks(_ context: inout GraphicsContext) {
        func outline(_ region: Int, dash: [CGFloat] = []) {
            let path = layout.path(region)
            var inside = context
            // Só por dentro da região, para não parecer que a vizinha também está marcada.
            inside.clip(to: path, style: FillStyle(eoFill: true))
            inside.stroke(path, with: .color(Theme.cell), lineWidth: 13)
            inside.stroke(path, with: .color(Theme.selection), style: StrokeStyle(lineWidth: 9, dash: dash))
        }
        if let hint {
            for region in hint.evidence where !hint.targets.contains(region) { outline(region, dash: [8, 6]) }
            for region in hint.targets { outline(region) }
            switch hint.move {
            case .paint(let region, let color):
                let shape = color.shape(center: layout.center(region), radius: layout.room(region) * 0.42)
                context.fill(shape, with: .color(color.paint))
                context.stroke(shape, with: .color(Theme.ink), lineWidth: 1.5)
            default: break
            }
        } else if let cursor, state.colors.indices.contains(cursor) {
            outline(cursor)
        }
    }
}

/// Um mapa quase todo pintado.
struct MapArtwork: View {
    private static let state: MapState = {
        let board = MapBoard(rows: [
            "AAAABBBB",
            "AACCCBBB",
            "DDCCCCEE",
            "DDDCFFEE",
            "GGDFFFEE",
            "GGGGFFFE",
        ], colors: ".......")!
        return MapState(board: board, colors: [.fourth, .first, .second, .third, .third, nil, .second])!
    }()
    private static let outline = MapOutline(of: state.board)

    var body: some View {
        GeometryReader { proxy in
            let layout = MapLayout(
                board: Self.state.board, outline: Self.outline,
                fitting: CGSize(width: proxy.size.width * 0.86, height: proxy.size.height * 0.86))
            Canvas { context, _ in MapPainter(state: Self.state, layout: layout).draw(&context) }
                .frame(width: layout.size.width, height: layout.size.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
