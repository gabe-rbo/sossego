import GraphKit

/// O grafo e o começo da partida. Não muda durante o jogo.
public struct UntangleBoard: Hashable, Sendable {
    /// O tamanho da mesa.
    public static let width = 1400, height = 1000
    /// O raio de um ponto. Uma ligação que passa por baixo de um ponto alheio também está embaraçada.
    public static let radius = 16

    public let edges: [GraphEdge]
    /// Os lugares do começo.
    public let start: [UntanglePoint]
    /// Um desenho sem cruzamentos. Só as dicas olham para ele: para vencer, qualquer desenho sem cruzamentos serve.
    public let reference: [UntanglePoint]

    /// Falha se há ligações repetidas, soltas ou de um ponto com ele mesmo, pontos sem ligação ou fora da mesa, ou se
    /// `reference` tem algum cruzamento.
    public init?(edges: [GraphEdge], start: [UntanglePoint], reference: [UntanglePoint]) {
        guard start.count == reference.count, (start + reference).allSatisfy(Self.contains),
              edges.allSatisfy({ start.indices.contains($0.a) && start.indices.contains($0.b) && $0.a != $0.b }),
              Set(edges.map { Set([$0.a, $0.b]) }).count == edges.count,
              Set(edges.flatMap { [$0.a, $0.b] }).count == start.count,
              UntangleTangles(of: reference, edges).count == 0
        else { return nil }
        self.edges = edges
        self.start = start
        self.reference = reference
    }

    public static func contains(_ point: UntanglePoint) -> Bool {
        (0...width).contains(point.x) && (0...height).contains(point.y)
    }

    /// Para cada ponto, as ligações que saem dele.
    public var incident: [[Int]] {
        var result = Array(repeating: [Int](), count: start.count)
        for (index, edge) in edges.enumerated() {
            result[edge.a].append(index)
            result[edge.b].append(index)
        }
        return result
    }

    public func other(_ edge: Int, from point: Int) -> Int { edges[edge].a == point ? edges[edge].b : edges[edge].a }
}

/// Um arquivo inválido é recusado ao abrir.
extension UntangleBoard: Codable {
    private enum CodingKeys: CodingKey { case edges, start, reference }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let edges = try container.decode([[Int]].self, forKey: .edges)
        guard edges.allSatisfy({ $0.count == 2 }), let board = UntangleBoard(
            edges: edges.map { GraphEdge($0[0], $0[1]) }, start: try container.decode([UntanglePoint].self, forKey: .start),
            reference: try container.decode([UntanglePoint].self, forKey: .reference))
        else {
            throw DecodingError.dataCorruptedError(forKey: .edges, in: container, debugDescription: "Tabuleiro de Desembaraçar inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(edges.map { [$0.a, $0.b] }, forKey: .edges)
        try container.encode(start, forKey: .start)
        try container.encode(reference, forKey: .reference)
    }
}

/// O que está embaraçado em um desenho.
public struct UntangleTangles: Equatable, Sendable {
    /// Quantos pares de ligações se cruzam, mais quantas vezes um ponto está sobre uma ligação alheia.
    public private(set) var count = 0
    /// Por ligação, em quantos desses casos ela está.
    public private(set) var byEdge: [Int]
    /// Pontos sobre uma ligação alheia.
    public private(set) var covered: Set<Int> = []

    public init(of points: [UntanglePoint], _ edges: [GraphEdge]) {
        byEdge = Array(repeating: 0, count: edges.count)
        for (index, edge) in edges.enumerated() {
            let (a, b) = (points[edge.a], points[edge.b])
            for later in edges.indices.dropFirst(index + 1) {
                let next = edges[later]
                guard edge.a != next.a, edge.a != next.b, edge.b != next.a, edge.b != next.b,
                      UntangleGeometry.crosses(a, b, points[next.a], points[next.b])
                else { continue }
                count += 1
                byEdge[index] += 1
                byEdge[later] += 1
            }
            for point in points.indices where point != edge.a && point != edge.b {
                guard UntangleGeometry.isNear(points[point], a, b, radius: UntangleBoard.radius) else { continue }
                count += 1
                byEdge[index] += 1
                covered.insert(point)
            }
        }
        // Dois pontos ligados só entre si podem ficar um sobre o outro sem tocar em ligação alheia.
        for edge in edges.indices {
            let (a, b) = (points[edges[edge].a], points[edges[edge].b])
            guard a.squaredDistance(to: b) < UntangleBoard.radius * UntangleBoard.radius * 4 else { continue }
            count += 1
            byEdge[edge] += 1
            covered.formUnion([edges[edge].a, edges[edge].b])
        }
    }
}
