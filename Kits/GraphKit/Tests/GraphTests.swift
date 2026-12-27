import GraphKit
import SuiteCore
import Testing

/// Referência lenta: os pontos que se alcançam a partir de `start`.
private func reachable(from start: Int, _ edges: [GraphEdge]) -> Set<Int> {
    var reached: Set = [start]
    var grew = true
    while grew {
        grew = false
        for edge in edges where reached.contains(edge.a) != reached.contains(edge.b) {
            reached.formUnion([edge.a, edge.b])
            grew = true
        }
    }
    return reached
}

private func randomGraph(_ random: inout SeededGenerator) -> (count: Int, edges: [GraphEdge]) {
    let count = 1 + random.int(below: 9)
    let edges = (0..<random.int(below: 14)).map { _ in GraphEdge(random.int(below: count), random.int(below: count)) }
    return (count, edges)
}

@Suite struct GraphTests {
    @Test func setsMatchReachability() {
        var random = SeededGenerator(seed: 1)
        for _ in 0..<3000 {
            let (count, edges) = randomGraph(&random)
            var sets = DisjointSets(count: count)
            for (index, edge) in edges.enumerated() {
                let wereApart = !reachable(from: edge.a, Array(edges[..<index])).contains(edge.b)
                #expect(sets.join(edge.a, edge.b) == wereApart)
            }
            for a in 0..<count {
                let group = reachable(from: a, edges)
                #expect(sets.size(of: a) == group.count)
                for b in 0..<count { #expect(sets.areJoined(a, b) == group.contains(b)) }
            }
        }
    }

    /// Uma ligação está em um ciclo exatamente quando as pontas continuam ligadas sem ela.
    @Test func cyclesMatchTheDefinition() {
        var random = SeededGenerator(seed: 2)
        var counts = [0, 0]
        for _ in 0..<6000 {
            let (count, edges) = randomGraph(&random)
            let answer = edgesInCycles(pointCount: count, edges: edges)
            for index in edges.indices {
                var others = edges
                others.remove(at: index)
                let expected = reachable(from: edges[index].a, others).contains(edges[index].b)
                #expect(answer[index] == expected, "\(edges) \(index)")
                counts[expected ? 1 : 0] += 1
            }
        }
        #expect(counts.allSatisfy { $0 > 5000 })
    }

    @Test func longPathsDoNotOverflowTheStack() {
        let count = 200_000
        let path = (1..<count).map { GraphEdge($0 - 1, $0) }
        #expect(!edgesInCycles(pointCount: count, edges: path).contains(true))
        #expect(!edgesInCycles(pointCount: count, edges: path + [GraphEdge(count - 1, 0)]).contains(false))
    }
}
