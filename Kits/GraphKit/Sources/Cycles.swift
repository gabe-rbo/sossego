/// Uma ligação sem direção entre dois pontos, numerados a partir de zero.
public struct GraphEdge: Hashable, Sendable {
    public let a: Int
    public let b: Int

    public init(_ a: Int, _ b: Int) {
        self.a = a
        self.b = b
    }
}

/// Para cada ligação, se ela faz parte de algum ciclo. Ramos que só encostam em um ciclo ficam de fora.
///
/// Ligações repetidas entre os mesmos pontos formam um ciclo entre si, e um ponto ligado a ele mesmo também.
/// É a busca em profundidade de Tarjan, sem recursão para não limitar o tamanho.
public func edgesInCycles(pointCount: Int, edges: [GraphEdge]) -> [Bool] {
    var incident = Array(repeating: [(edge: Int, other: Int)](), count: pointCount)
    for (index, edge) in edges.enumerated() {
        incident[edge.a].append((index, edge.b))
        if edge.a != edge.b { incident[edge.b].append((index, edge.a)) }
    }

    var inCycle = Array(repeating: true, count: edges.count)
    /// Ordem de visita, e a menor ordem que se alcança dali sem voltar pela ligação de chegada.
    var order = Array(repeating: -1, count: pointCount)
    var low = order
    var clock = 0
    for start in 0..<pointCount where order[start] < 0 {
        var path = [(point: start, arrival: -1, next: 0)]
        order[start] = clock
        low[start] = clock
        clock += 1
        while let (point, arrival, next) = path.last {
            if next < incident[point].count {
                path[path.count - 1].next += 1
                let (edge, other) = incident[point][next]
                if edge == arrival { continue }
                if order[other] < 0 {
                    order[other] = clock
                    low[other] = clock
                    clock += 1
                    path.append((other, edge, 0))
                } else {
                    low[point] = min(low[point], order[other])
                }
            } else {
                path.removeLast()
                guard let parent = path.last?.point else { continue }
                low[parent] = min(low[parent], low[point])
                // Nada abaixo volta para cima: cortar esta ligação separaria o grafo.
                if low[point] > order[parent] { inCycle[arrival] = false }
            }
        }
    }
    return inCycle
}
