import ArcadeKit

/// O trilho entre dois pontos: uma curva suave que só depende deles, para um bonde no caminho nunca saltar
/// quando o resto da linha muda.
public struct Track: Sendable {
    public let start: Vector
    public let control: Vector
    public let end: Vector
    /// Quantas vezes passa sobre a água.
    public let crossings: Int
    public let length: Double

    private let points: [Vector]
    /// Distância percorrida até cada ponto.
    private let marks: [Double]

    private static let samples = 32
    private static let bend = 0.13

    public init(from start: Vector, to end: Vector, in town: Town) {
        let middle = (start + end) * 0.5, along = end - start
        let side = Vector(-along.y, along.x) * Self.bend
        // Por fora do centro, para as linhas circulares ficarem redondas.
        let outward = middle - Town.center
        let sign: Double = side.x * outward.x + side.y * outward.y >= 0 ? 1 : -1
        let choices = [sign, -sign].map { sign in
            let control = middle + side * (sign * 2)
            let points = Self.sample(start, control, end)
            return (control: control, points: points, crossings: Self.crossings(points, town))
        }
        let best = choices[1].crossings < choices[0].crossings ? choices[1] : choices[0]
        self.start = start
        self.end = end
        control = best.control
        points = best.points
        crossings = best.crossings
        var marks = [0.0]
        for index in 1..<points.count { marks.append(marks[index - 1] + (points[index] - points[index - 1]).length) }
        self.marks = marks
        length = marks[marks.count - 1]
    }

    private static func sample(_ start: Vector, _ control: Vector, _ end: Vector) -> [Vector] {
        (0...samples).map { index in
            let t = Double(index) / Double(samples), s = 1 - t
            return start * (s * s) + control * (2 * s * t) + end * (t * t)
        }
    }

    private static func crossings(_ points: [Vector], _ town: Town) -> Int {
        var count = 0, wasWater = false
        for point in points {
            let isWater = town.isWater(point)
            if isWater, !wasWater { count += 1 }
            wasWater = isWater
        }
        return count
    }

    /// Lugar e direção depois de andar `distance` desde o começo.
    public func position(at distance: Double) -> (place: Vector, heading: Vector) {
        var low = 0, high = points.count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if marks[middle] <= distance { low = middle } else { high = middle }
        }
        let step = marks[high] - marks[low]
        let t = step == 0 ? 0 : min(1, max(0, (distance - marks[low]) / step))
        // A direção vem da derivada da curva, que não dá trancos entre as amostras.
        let u = (Double(low) + t) / Double(points.count - 1)
        let heading = (control - start) * (1 - u) + (end - control) * u
        let size = max(heading.length, 1e-9)
        return (points[low] + (points[high] - points[low]) * t, heading * (1 / size))
    }

    /// Trechos sobre a água, em distância desde o começo.
    public func spans(in town: Town) -> [ClosedRange<Double>] {
        var spans: [ClosedRange<Double>] = [], open: Double?
        for index in points.indices {
            if town.isWater(points[index]) {
                if open == nil { open = marks[max(0, index - 1)] }
            } else if let from = open {
                spans.append(from...marks[index])
                open = nil
            }
        }
        return spans
    }

    public func distance(to place: Vector) -> Double {
        var nearest = Double.infinity
        for index in 1..<points.count {
            nearest = min(nearest, distanceFrom(place, toSegment: points[index - 1], points[index]))
        }
        return nearest
    }
}
