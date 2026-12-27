/// Posição ou velocidade nos campos dos arcades, em casas. O eixo `y` cresce para baixo.
public struct Vector: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vector(0, 0)

    public static func + (a: Vector, b: Vector) -> Vector { Vector(a.x + b.x, a.y + b.y) }
    public static func - (a: Vector, b: Vector) -> Vector { Vector(a.x - b.x, a.y - b.y) }
    public static func * (a: Vector, k: Double) -> Vector { Vector(a.x * k, a.y * k) }
    public static func += (a: inout Vector, b: Vector) { a = a + b }

    public var length: Double { (x * x + y * y).squareRoot() }
}
