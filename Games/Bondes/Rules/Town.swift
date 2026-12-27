import ArcadeKit

/// O que há em um ponto, e aonde um passageiro quer ir.
public enum Place: Int, Codable, CaseIterable, Sendable {
    case home, market, school, park, clinic, stadium, theater, harbor

    public static let common: [Place] = [.home, .market, .school]
    /// Aparecem uma vez só em cada cidade.
    public static let landmarks: [Place] = [.park, .clinic, .stadium, .theater, .harbor]

    public var name: String {
        switch self {
        case .home: "Vila"
        case .market: "Feira"
        case .school: "Escola"
        case .park: "Praça"
        case .clinic: "Posto de saúde"
        case .stadium: "Estádio"
        case .theater: "Teatro"
        case .harbor: "Porto"
        }
    }
}

/// Um corpo d'água, já suavizado em muitos pontos.
public struct Water: Sendable {
    public enum Shape: Sendable {
        case river(width: Double)
        case lake
    }

    public let shape: Shape
    public let points: [Vector]

    static func river(_ width: Double, _ points: [Vector]) -> Water {
        Water(shape: .river(width: width), points: smooth(points, closed: false))
    }

    static func lake(_ points: [Vector]) -> Water { Water(shape: .lake, points: smooth(points, closed: true)) }

    /// Distância até a margem: negativa dentro da água.
    func distance(to place: Vector) -> Double {
        var nearest = Double.infinity
        var isInside = false
        let isLake = if case .lake = shape { true } else { false }
        for index in points.indices {
            guard isLake || index > 0 else { continue }
            let a = points[index == 0 ? points.count - 1 : index - 1], b = points[index]
            nearest = min(nearest, distanceFrom(place, toSegment: a, b))
            if (a.y > place.y) != (b.y > place.y), place.x < (b.x - a.x) * (place.y - a.y) / (b.y - a.y) + a.x {
                isInside.toggle()
            }
        }
        switch shape {
        case .river(let width): return nearest - width / 2
        case .lake: return isInside ? -nearest : nearest
        }
    }

    /// Curva de Catmull–Rom que passa por todos os pontos.
    private static func smooth(_ points: [Vector], closed: Bool) -> [Vector] {
        let count = points.count
        func at(_ index: Int) -> Vector {
            closed ? points[(index + count) % count] : points[min(max(index, 0), count - 1)]
        }
        var result = closed ? [] : [points[0]]
        for index in 0..<(closed ? count : count - 1) {
            let (p0, p1, p2, p3) = (at(index - 1), at(index), at(index + 1), at(index + 2))
            for step in 1...10 {
                let t = Double(step) / 10
                let a = p1 * 2, b = p2 - p0, c = p0 * 2 - p1 * 5 + p2 * 4 - p3, d = p1 * 3 - p0 - p2 * 3 + p3
                result.append((a + b * t + c * (t * t) + d * (t * t * t)) * 0.5)
            }
        }
        return result
    }
}

public func distanceFrom(_ place: Vector, toSegment a: Vector, _ b: Vector) -> Double {
    let along = b - a, gap = place - a
    let square = along.x * along.x + along.y * along.y
    let t = square == 0 ? 0 : min(1, max(0, (gap.x * along.x + gap.y * along.y) / square))
    return (gap - along * t).length
}

/// O terreno de uma cidade. As medidas são em quadras.
public struct Town: Sendable {
    public static let width = 26.0
    public static let height = 16.0
    public static var center: Vector { Vector(width / 2, height / 2) }

    public let name: String
    public let water: [Water]
    /// Pontes do começo da partida.
    public let bridges: Int

    public func isWater(_ place: Vector) -> Bool { water.contains { $0.distance(to: place) < 0 } }
    func isShore(_ place: Vector, margin: Double) -> Bool { water.contains { $0.distance(to: place) < margin } }

    public static let all: [Town] = [
        Town(name: "Enseada", water: [
            .lake([Vector(28, 8.6), Vector(23.5, 9.6), Vector(20, 11.6), Vector(16.6, 12.6), Vector(13, 14.2),
                   Vector(10, 18), Vector(20, 20), Vector(30, 18)]),
            .river(1.0, [Vector(7.6, -1), Vector(9, 2.6), Vector(11.4, 5.4), Vector(13, 8.2), Vector(14.8, 10.6),
                         Vector(16.2, 13.4)]),
        ], bridges: 3),
        Town(name: "Dois Rios", water: [
            .river(1.1, [Vector(-1, 5.2), Vector(5, 6), Vector(9.6, 8.4), Vector(13.6, 8.2), Vector(18, 5.6),
                         Vector(22, 4.8), Vector(27, 2.4)]),
            .river(1.1, [Vector(13.6, 8.2), Vector(14.8, 11), Vector(13.4, 14), Vector(14, 17)]),
        ], bridges: 3),
        Town(name: "Lagoa", water: [
            .lake([Vector(10.4, 7.6), Vector(11.6, 6.3), Vector(13.8, 6.6), Vector(15.8, 7.2), Vector(15.6, 9),
                   Vector(13.6, 9.7), Vector(11.4, 9.3)]),
            .river(0.8, [Vector(15, 8.8), Vector(17.4, 10.6), Vector(19, 13.4), Vector(22.6, 17)]),
            .river(0.8, [Vector(11.4, 7.2), Vector(8.4, 5.2), Vector(6.4, 2.4), Vector(5.6, -1)]),
        ], bridges: 3),
        Town(name: "Três Ilhas", water: [
            .river(1.5, [Vector(8.6, -1), Vector(9.6, 3.4), Vector(9, 8), Vector(10.2, 12), Vector(9, 17)]),
            .river(1.5, [Vector(18.4, -1), Vector(16.8, 4), Vector(17.6, 9), Vector(16.6, 13), Vector(18, 17)]),
        ], bridges: 4),
    ]
}
