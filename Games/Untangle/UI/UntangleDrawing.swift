import SuiteUI
import SwiftUI
import UntangleRules

/// Converte entre a mesa das regras e a tela.
struct UntangleLayout {
    /// Folga em volta, em unidades da mesa, para um ponto na beirada aparecer inteiro.
    private static let margin = 26.0

    let scale: Double
    let size: CGSize

    init(fitting space: CGSize) {
        let (width, height) = (Double(UntangleBoard.width) + 2 * Self.margin, Double(UntangleBoard.height) + 2 * Self.margin)
        scale = max(0.01, min(space.width / width, space.height / height))
        size = CGSize(width: width * scale, height: height * scale)
    }

    func location(_ point: UntanglePoint) -> CGPoint {
        CGPoint(x: (Double(point.x) + Self.margin) * scale, y: (Double(point.y) + Self.margin) * scale)
    }

    /// O lugar da mesa mais próximo, sempre dentro dela.
    func place(at location: CGPoint) -> UntanglePoint {
        UntanglePoint(
            min(UntangleBoard.width, max(0, Int((location.x / scale - Self.margin).rounded()))),
            min(UntangleBoard.height, max(0, Int((location.y / scale - Self.margin).rounded()))))
    }

    var radius: Double { max(5, Double(UntangleBoard.radius) * scale) }
}

struct UntanglePainter {
    let board: UntangleBoard
    /// Onde desenhar cada ponto, já contando o que está no ar.
    let points: [UntanglePoint]
    let layout: UntangleLayout
    var selected: Int?
    var isHolding = false
    var hint: UntangleHint?
    /// Só a ilustração usa pontos maiores.
    var radius: Double?

    func draw(_ context: inout GraphicsContext) {
        let tangles = UntangleTangles(of: points, board.edges)
        let radius = radius ?? layout.radius, thin = max(1, radius * 0.18), places = points.map(layout.location)
        func line(_ a: CGPoint, _ b: CGPoint) -> Path {
            Path { path in
                path.move(to: a)
                path.addLine(to: b)
            }
        }
        func disc(_ center: CGPoint, _ radius: Double) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        }

        // As embaraçadas vão por baixo, finas; as livres, por cima, grossas.
        var neighbors: Set<Int> = []
        for wantsFree in [false, true] {
            for (index, edge) in board.edges.enumerated() where (tangles.byEdge[index] == 0) == wantsFree {
                let path = line(places[edge.a], places[edge.b])
                if edge.a == selected || edge.b == selected {
                    neighbors.insert(edge.a == selected ? edge.b : edge.a)
                    context.stroke(
                        path, with: .color(Theme.selection),
                        style: StrokeStyle(lineWidth: wantsFree ? thin * 2.4 : thin * 1.5, lineCap: .round))
                } else {
                    context.stroke(
                        path, with: .color(wantsFree ? Theme.done : Theme.faintInk),
                        style: StrokeStyle(lineWidth: wantsFree ? thin * 2.4 : thin, lineCap: .round))
                }
            }
        }

        if let hint {
            let point = hint.move.point, target = layout.location(hint.move.place)
            let dashes = StrokeStyle(lineWidth: thin * 1.4, lineCap: .round, dash: [radius * 0.6, radius * 0.7])
            // O caminho termina na borda do círculo de chegada.
            let (dx, dy) = (target.x - places[point].x, target.y - places[point].y), length = hypot(dx, dy)
            if length > radius * 1.7 {
                let share = (length - radius * 1.7) / length
                let end = CGPoint(x: places[point].x + dx * share, y: places[point].y + dy * share)
                context.stroke(line(places[point], end), with: .color(Theme.selection), style: dashes)
            }
            context.fill(disc(target, radius * 1.7), with: .color(Theme.selection.opacity(0.22)))
            context.stroke(disc(target, radius * 1.7), with: .color(Theme.selection), style: dashes)
        }

        for (index, place) in places.enumerated() {
            let isCovered = tangles.covered.contains(index), isChosen = index == selected
            if isChosen {
                context.fill(disc(place, radius * (isHolding ? 2.3 : 1.8)), with: .color(Theme.selection.opacity(0.28)))
            }
            // Um ponto sobre uma ligação alheia ganha um anel, além da cor.
            if isCovered { context.stroke(disc(place, radius * 1.5), with: .color(Theme.error), lineWidth: thin * 1.6) }
            let isLit = isChosen || neighbors.contains(index) || hint?.move.point == index
            context.fill(disc(place, radius), with: .color(isLit ? Theme.selection : Theme.ink))
            context.stroke(disc(place, radius), with: .color(Theme.cell), lineWidth: thin)
            // Os vizinhos do escolhido ficam vazados, para não depender só da cor.
            if neighbors.contains(index) { context.fill(disc(place, radius * 0.45), with: .color(Theme.cell)) }
        }
    }
}

/// Um grafo pequeno, com um ponto ainda fora do lugar.
struct UntangleArtwork: View {
    private static let board: UntangleBoard = {
        let good = [(190, 230), (700, 90), (1210, 230), (480, 480), (930, 480), (250, 820), (720, 860), (1180, 800)]
            .map { UntanglePoint($0.0, $0.1) }
        var start = good
        start[6] = UntanglePoint(700, 300)
        let edges = [(0, 1), (1, 2), (0, 3), (1, 3), (1, 4), (2, 4), (3, 4), (0, 5), (3, 5), (5, 6), (3, 6), (4, 6), (4, 7), (6, 7), (2, 7)]
        return UntangleBoard(edges: edges.map { .init($0.0, $0.1) }, start: start, reference: good)!
    }()

    var body: some View {
        Canvas { context, size in
            let layout = UntangleLayout(fitting: CGSize(width: size.width - 24, height: size.height - 16))
            context.translateBy(x: (size.width - layout.size.width) / 2, y: (size.height - layout.size.height) / 2)
            UntanglePainter(board: Self.board, points: Self.board.start, layout: layout, selected: 6, radius: 7).draw(&context)
        }
        .background(Theme.backdrop)
    }
}
