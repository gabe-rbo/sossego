/// Um lugar da mesa, em unidades inteiras. As contas são exatas: nenhum cruzamento depende de arredondamento.
public struct UntanglePoint: Hashable, Sendable {
    public var x: Int
    public var y: Int

    public init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }

    func squaredDistance(to other: Self) -> Int { (x - other.x) * (x - other.x) + (y - other.y) * (y - other.y) }
}

/// São salvos como um par de números.
extension UntanglePoint: Codable {
    public init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        self.init(try container.decode(Int.self), try container.decode(Int.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(x)
        try container.encode(y)
    }
}

enum UntangleGeometry {
    /// Positivo se `c` fica de um lado da reta que vai de `a` a `b`, negativo do outro e zero em cima dela.
    static func side(_ a: UntanglePoint, _ b: UntanglePoint, _ c: UntanglePoint) -> Int {
        (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    }

    /// Se os dois segmentos se cortam no meio. Só encostar não conta aqui: é `isNear` que cuida disso.
    static func crosses(_ a: UntanglePoint, _ b: UntanglePoint, _ c: UntanglePoint, _ d: UntanglePoint) -> Bool {
        side(a, b, c).signum() * side(a, b, d).signum() < 0 && side(c, d, a).signum() * side(c, d, b).signum() < 0
    }

    /// Se `p` fica a menos de `radius` do segmento.
    static func isNear(_ p: UntanglePoint, _ a: UntanglePoint, _ b: UntanglePoint, radius: Int) -> Bool {
        let length = a.squaredDistance(to: b)
        let along = (p.x - a.x) * (b.x - a.x) + (p.y - a.y) * (b.y - a.y)
        if along <= 0 { return p.squaredDistance(to: a) < radius * radius }
        if along >= length { return p.squaredDistance(to: b) < radius * radius }
        let height = side(a, b, p)
        return height * height < radius * radius * length
    }
}
