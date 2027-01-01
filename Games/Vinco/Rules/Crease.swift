/// A reta de uma dobra, nas coordenadas da mesa: x para a direita, y para baixo, em casas.
public struct Crease: Hashable, Codable, Sendable {
    public enum Axis: Int, CaseIterable, Codable, Sendable {
        /// x = offset
        case vertical
        /// y = offset
        case horizontal
        /// x + y = offset, sobe da esquerda para a direita
        case rising
        /// x − y = offset, desce da esquerda para a direita
        case falling
    }

    public let axis: Axis
    public let offset: Int

    public init(_ axis: Axis, _ offset: Int) {
        self.axis = axis
        self.offset = offset
    }

    /// Todas as que cortam uma mesa de 8 × 8 casas.
    static let all: [Crease] = (1...7).map { Crease(.vertical, $0) } + (1...7).map { Crease(.horizontal, $0) }
        + (1...15).map { Crease(.rising, $0) } + (-7...7).map { Crease(.falling, $0) }

    /// De que lado fica um ponto: negativo, zero em cima da reta, ou positivo.
    public func side(x: Double, y: Double) -> Double { measure(x, y) - Double(offset) }

    func measure(_ x: Double, _ y: Double) -> Double {
        switch axis {
        case .vertical: x
        case .horizontal: y
        case .rising: x + y
        case .falling: x - y
        }
    }

    /// O reflexo de um ponto.
    public func reflect(x: Double, y: Double) -> (x: Double, y: Double) {
        let c = Double(offset)
        return switch axis {
        case .vertical: (2 * c - x, y)
        case .horizontal: (x, 2 * c - y)
        case .rising: (c - y, c - x)
        case .falling: (y + c, x - c)
        }
    }

    /// Os triângulos do lado negativo da reta.
    var lowSide: Silhouette {
        var result = Silhouette.empty
        for row in 0..<8 {
            for column in 0..<8 {
                // O centro de cada triângulo, que nunca cai em cima de uma linha.
                for (part, dx, dy) in [(Silhouette.Part.top, 0.5, 0.2), (.right, 0.8, 0.5), (.bottom, 0.5, 0.8), (.left, 0.2, 0.5)]
                where side(x: Double(column) + dx, y: Double(row) + dy) < 0 {
                    result[part] |= 1 << UInt64(row * 8 + column)
                }
            }
        }
        return result
    }
}

/// Uma dobra: a reta e o lado que se levanta. O papel inteiro dobra junto, com todas as camadas.
public struct Fold: Hashable, Codable, Sendable {
    public let crease: Crease
    /// Se quem se move é o lado negativo: esquerda, cima, ou o canto de cima.
    public let movesLow: Bool

    public init(_ crease: Crease, movesLow: Bool) {
        self.crease = crease
        self.movesLow = movesLow
    }

    /// O mesmo, com a máscara do lado que se move já pronta.
    struct Ready: Sendable {
        let fold: Fold
        let moving: Silhouette
    }

    static let ready: [Ready] = Crease.all.flatMap { crease in
        let low = crease.lowSide, all = Silhouette(cells: .max)
        return [Ready(fold: Fold(crease, movesLow: true), moving: low), Ready(fold: Fold(crease, movesLow: false), moving: all.subtracting(low))]
    }

    private static let places = Dictionary(uniqueKeysWithValues: ready.enumerated().map { ($1.fold, $0) })
    var ready: Ready? { Self.places[self].map { Self.ready[$0] } }
}

extension Fold.Ready {
    /// A mancha depois da dobra, ou `nil` se ela não corta o papel ou se ele sairia da mesa.
    @inline(__always) func callAsFunction(_ paper: Silhouette, table: Silhouette) -> Silhouette? {
        let moved = paper & moving
        guard !moved.isEmpty else { return nil }
        let kept = paper.subtracting(moving)
        guard !kept.isEmpty else { return nil }
        let landed = moved.reflected(in: fold.crease)
        guard landed.area == moved.area, landed.isSubset(of: table) else { return nil }
        return kept | landed
    }
}
