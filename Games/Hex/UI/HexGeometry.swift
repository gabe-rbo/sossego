import HexRules
import SuiteCore
import SwiftUI

/// Hexágonos com a ponta para cima em um losango: cada linha fica meia casa à direita da anterior.
struct HexGeometry: Equatable {
    enum Edge: CaseIterable { case top, bottom, left, right }

    static let maximumRadius: CGFloat = 34
    /// Largura visível da faixa de cada borda, em raios.
    static let band: CGFloat = 0.4

    let side: Int
    /// Do centro da casa até uma ponta.
    let radius: CGFloat
    /// Centro da casa `(0, 0)`.
    let origin: CGPoint

    init(side: Int, radius: CGFloat, origin: CGPoint) {
        self.side = side
        self.radius = radius
        self.origin = origin
    }

    /// O maior tabuleiro centralizado que cabe em `size`, contando as faixas e as coordenadas.
    init(side: Int, fitting size: CGSize) {
        let half = sqrt(3) / 2
        let last = CGFloat(side - 1)
        // Limites em raios, a partir do centro de `(0, 0)`: à esquerda e em cima sobra para as coordenadas.
        let minX = -half - Self.band - 0.9
        let maxX = sqrt(3) * 1.5 * last + half + Self.band + 0.05
        let minY = -1 - Self.band - 0.9
        let maxY = 1.5 * last + 1 + Self.band + 0.05
        let radius = max(1, min(Self.maximumRadius, size.width / (maxX - minX), size.height / (maxY - minY)))
        self.init(side: side, radius: radius, origin: CGPoint(
            x: (size.width - (maxX + minX) * radius) / 2,
            y: (size.height - (maxY + minY) * radius) / 2))
    }

    /// Vale também para casas fora do tabuleiro, como na ilustração.
    func center(of point: GridPoint) -> CGPoint {
        CGPoint(
            x: origin.x + sqrt(3) * radius * (CGFloat(point.column) + CGFloat(point.row) / 2),
            y: origin.y + 1.5 * radius * CGFloat(point.row))
    }

    /// A casa sob o ponteiro, ou `nil` fora do losango.
    func point(at location: CGPoint) -> GridPoint? {
        func distance(_ point: GridPoint) -> CGFloat {
            let center = center(of: point)
            return hypot(center.x - location.x, center.y - location.y)
        }
        let size = GridSize(rows: side, columns: side)
        guard let nearest = size.points.min(by: { distance($0) < distance($1) }),
              hexagon(at: nearest).contains(location)
        else { return nil }
        return nearest
    }

    func hexagon(at point: GridPoint) -> Path {
        var path = Path()
        path.addLines((0..<6).map { vertex($0, of: point) })
        path.closeSubpath()
        return path
    }

    /// Pontas em sentido horário: 0 em cima, 3 embaixo.
    private func vertex(_ index: Int, of point: GridPoint) -> CGPoint {
        let center = center(of: point)
        let angle = (CGFloat(index) * 60 - 90) * .pi / 180
        return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }

    /// Nos dois cantos agudos as faixas se encontram numa ponta. `outside` é o ângulo, em graus, da normal
    /// da faixa azul ali; a vermelha fica 60° adiante.
    var acuteCorners: [(position: CGPoint, outside: Double)] {
        [(vertex(5, of: GridPoint(0, 0)), 180), (vertex(2, of: GridPoint(side - 1, side - 1)), 0)]
    }

    /// O contorno em zigue-zague de uma borda. Nos dois cantos obtusos, uma aresta é dividida ao meio entre
    /// as duas cores.
    func outline(of edge: Edge) -> Path {
        let last = side - 1
        var points = (0..<side).flatMap { index in
            switch edge {
            case .top: [5, 0, 1].map { vertex($0, of: GridPoint(0, index)) }
            case .bottom: [4, 3, 2].map { vertex($0, of: GridPoint(last, index)) }
            case .left: [5, 4, 3].map { vertex($0, of: GridPoint(index, 0)) }
            case .right: [0, 1, 2].map { vertex($0, of: GridPoint(index, last)) }
            }
        }
        func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        let count = points.count
        switch edge {
        case .top: points[count - 1] = middle(points[count - 2], points[count - 1])
        case .right: points[0] = middle(points[0], points[1])
        case .left: points[count - 1] = middle(points[count - 2], points[count - 1])
        case .bottom: points[0] = middle(points[0], points[1])
        }
        var path = Path()
        path.addLines(points)
        return path
    }
}
