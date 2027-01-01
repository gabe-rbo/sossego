/// Um ponto da mesa em **meias casas**: as dobras só cruzam em casas inteiras ou meias, então a conta é toda em inteiros.
public struct HalfPoint: Hashable, Sendable {
    public let x: Int
    public let y: Int

    public init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }

    static func - (a: Self, b: Self) -> Self { Self(a.x - b.x, a.y - b.y) }

    /// Positivo se `other` está para um lado, negativo para o outro, zero na mesma reta.
    func cross(_ other: Self) -> Int { x * other.y - y * other.x }
}

extension Silhouette {
    /// Os contornos da mancha, cada um fechado e só com as quinas, sem pontos no meio de um lado reto.
    public var outline: [[HalfPoint]] {
        // Cada triângulo dá os três lados, sempre no mesmo sentido. Um lado entre dois triângulos aparece nos dois
        // sentidos e se cancela; sobra a beirada.
        var edges: Set<Edge> = []
        for (part, row, column) in triangles {
            let corners = Self.corners(part, row: row, column: column)
            for index in 0..<3 {
                let edge = Edge(from: corners[index], to: corners[(index + 1) % 3])
                if edges.remove(Edge(from: edge.to, to: edge.from)) == nil { edges.insert(edge) }
            }
        }
        var leaving: [HalfPoint: [HalfPoint]] = [:]
        // A ordem de um conjunto muda a cada execução, e o contorno não pode mudar.
        for edge in edges.sorted() { leaving[edge.from, default: []].append(edge.to) }
        var loops: [[HalfPoint]] = []
        for edge in edges.sorted() {
            guard leaving[edge.from]?.contains(edge.to) == true else { continue }
            var loop: [HalfPoint] = [], place = edge.from
            while let next = leaving[place]?.popLast() {
                loop.append(place)
                place = next
            }
            let count = loop.count
            loops.append(loop.indices.compactMap { index in
                let before = loop[(index + count - 1) % count], after = loop[(index + 1) % count]
                return (loop[index] - before).cross(after - loop[index]) == 0 ? nil : loop[index]
            })
        }
        return loops
    }

    private struct Edge: Hashable, Comparable {
        let from, to: HalfPoint

        static func < (a: Self, b: Self) -> Bool { (a.from.y, a.from.x, a.to.y, a.to.x) < (b.from.y, b.from.x, b.to.y, b.to.x) }
    }

    /// Os triângulos da mancha, linha por linha.
    public var triangles: [(part: Part, row: Int, column: Int)] {
        (0..<8).flatMap { row in
            (0..<8).flatMap { column in
                Part.allCases.filter { contains($0, row: row, column: column) }.map { ($0, row, column) }
            }
        }
    }

    /// As três pontas de um triângulo, no sentido do relógio.
    static func corners(_ part: Part, row: Int, column: Int) -> [HalfPoint] {
        let (x, y) = (2 * column, 2 * row), center = HalfPoint(x + 1, y + 1)
        return switch part {
        case .top: [HalfPoint(x, y), HalfPoint(x + 2, y), center]
        case .right: [HalfPoint(x + 2, y), HalfPoint(x + 2, y + 2), center]
        case .bottom: [HalfPoint(x + 2, y + 2), HalfPoint(x, y + 2), center]
        case .left: [HalfPoint(x, y + 2), HalfPoint(x, y), center]
        }
    }

    /// As retas que passam por um lado do contorno: as dobras que dá para adivinhar só de olhar o tracejado.
    public var visibleCreases: Set<Crease> {
        var result: Set<Crease> = []
        for loop in outline {
            for (index, a) in loop.enumerated() {
                let b = loop[(index + 1) % loop.count]
                for axis in Crease.Axis.allCases {
                    let (from, to) = (axis.measure(a), axis.measure(b))
                    // Em meias casas, uma reta de dobra tem medida par.
                    if from == to, from % 2 == 0 { result.insert(Crease(axis, from / 2)) }
                }
            }
        }
        return result
    }
}

extension Crease.Axis {
    func measure(_ point: HalfPoint) -> Int {
        switch self {
        case .vertical: point.x
        case .horizontal: point.y
        case .rising: point.x + point.y
        case .falling: point.x - point.y
        }
    }
}
