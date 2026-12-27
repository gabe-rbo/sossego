import DefenseKit

/// Um caminho suave por pontos de controle, medido em casas andadas.
public struct Route: Sendable {
    /// Uma amostra a cada `spacing` casas, para achar a posição sem busca.
    private static let spacing = 0.05
    public let samples: [Place]
    public let length: Double

    /// Curva de Catmull–Rom pelos pontos dados.
    public init(_ points: [Place]) {
        precondition(points.count >= 2, "Uma rota precisa de dois pontos.")
        var dense: [Place] = []
        for index in 0..<points.count - 1 {
            let p1 = points[index], p2 = points[index + 1]
            let p0 = index > 0 ? points[index - 1] : p1 * 2 - p2
            let p3 = index + 2 < points.count ? points[index + 2] : p2 * 2 - p1
            for step in 0..<80 {
                let t = Double(step) / 80
                let a = p1 * 2 + (p2 - p0) * t
                let b = (p0 * 2 - p1 * 5 + p2 * 4 - p3) * (t * t)
                let c = (p1 * 3 - p0 - p2 * 3 + p3) * (t * t * t)
                dense.append((a + b + c) * 0.5)
            }
        }
        dense.append(points[points.count - 1])

        var even = [dense[0]]
        var walked = 0.0
        var next = Self.spacing
        for (from, to) in zip(dense, dense.dropFirst()) {
            let gap = from.distance(to: to)
            while gap > 0, walked + gap >= next {
                even.append(from.mixed(with: to, (next - walked) / gap))
                next += Self.spacing
            }
            walked += gap
        }
        samples = even
        length = Double(even.count - 1) * Self.spacing
    }

    public func point(at distance: Double) -> Place {
        let exact = min(max(distance, 0), length) / Self.spacing
        let index = min(Int(exact), samples.count - 2)
        return samples[index].mixed(with: samples[index + 1], exact - Double(index))
    }

    /// Rumo de quem anda, com comprimento 1.
    public func heading(at distance: Double) -> Place {
        (point(at: distance + 0.15) - point(at: distance - 0.15)).direction
    }

    /// Posição de quem anda desviado `offset` casas para a direita do rumo.
    public func point(at distance: Double, offset: Double) -> Place {
        let heading = heading(at: distance)
        return point(at: distance) + Place(-heading.y, heading.x) * offset
    }

    /// O ponto do caminho mais perto de `place`: a distância andada até ele e o quanto está longe.
    public func nearest(to place: Place) -> (distance: Double, gap: Double) {
        var best = (index: 0, square: Double.greatestFiniteMagnitude)
        for (index, sample) in samples.enumerated() {
            let gap = sample - place
            let square = gap.x * gap.x + gap.y * gap.y
            if square < best.square { best = (index, square) }
        }
        return (Double(best.index) * Self.spacing, best.square.squareRoot())
    }
}
