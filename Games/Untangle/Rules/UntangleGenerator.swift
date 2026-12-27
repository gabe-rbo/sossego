import GraphKit
import SuiteCore

enum UntangleGenerator {
    /// A menor distância entre dois pontos do desenho de origem.
    private static let spacing = 110
    /// A folga entre um ponto e uma ligação alheia no desenho de origem: o dobro do que a regra pede.
    private static let clearance = UntangleBoard.radius * 2

    /// O grafo nasce de um desenho sem cruzamentos, então sempre há resposta. Cada tentativa tem a sua própria semente.
    static func board(options: UntangleOptions, seed: UInt64) throws -> UntangleBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = attempt(options, random: &random) { return board }
        }
    }

    private static func attempt(_ options: UntangleOptions, random: inout SeededGenerator) -> UntangleBoard? {
        let count = options.size.rawValue, target = count * options.difficulty.density / 10
        guard let points = scatter(count, random: &random) else { return nil }
        var edges = triangulation(points)
        // No difícil, tirar dois pontos quaisquer não separa o resto; nos outros níveis, tirar um só.
        let strength = options.difficulty == .hard ? 3 : 2
        guard isConnected(edges, count, removing: strength - 1) else { return nil }
        for edge in random.shuffled(edges) where edges.count > target {
            let fewer = edges.filter { $0 != edge }
            if isConnected(fewer, count, removing: strength - 1) { edges = fewer }
        }
        guard edges.count <= target + 1 else { return nil }

        // Começa em uma elipse, em ordem embaralhada, e com bastante coisa cruzada.
        // Nenhum ponto começa sobre uma ligação alheia: esse aviso só deve aparecer por algo que o jogador fez.
        let ring = ring(count)
        for _ in 0..<60 {
            let start = random.shuffled(ring), tangles = UntangleTangles(of: start, edges)
            if tangles.count >= count, tangles.covered.isEmpty {
                return UntangleBoard(edges: random.shuffled(edges), start: start, reference: points)
            }
        }
        return nil
    }

    /// Pontos ao acaso, sem dois perto demais. `nil` se não couberam.
    private static func scatter(_ count: Int, random: inout SeededGenerator) -> [UntanglePoint]? {
        var points: [UntanglePoint] = []
        for _ in 0..<count * 60 where points.count < count {
            let point = UntanglePoint(
                60 + random.int(below: UntangleBoard.width - 119), 60 + random.int(below: UntangleBoard.height - 119))
            if points.allSatisfy({ $0.squaredDistance(to: point) >= spacing * spacing }) { points.append(point) }
        }
        return points.count == count ? points : nil
    }

    /// Liga os pontos, das ligações mais curtas às mais longas, sempre que uma não cruza as anteriores nem passa rente a um ponto.
    private static func triangulation(_ points: [UntanglePoint]) -> [GraphEdge] {
        let pairs = points.indices.flatMap { a in points.indices.dropFirst(a + 1).map { GraphEdge(a, $0) } }
            .map { (edge: $0, length: points[$0.a].squaredDistance(to: points[$0.b])) }
            .sorted { ($0.length, $0.edge.a, $0.edge.b) < ($1.length, $1.edge.a, $1.edge.b) }
        var edges: [GraphEdge] = []
        for (edge, _) in pairs {
            let (a, b) = (points[edge.a], points[edge.b])
            let isFree = points.indices.allSatisfy {
                $0 == edge.a || $0 == edge.b || !UntangleGeometry.isNear(points[$0], a, b, radius: clearance)
            } && edges.allSatisfy {
                [$0.a, $0.b].contains(edge.a) || [$0.a, $0.b].contains(edge.b)
                    || !UntangleGeometry.crosses(a, b, points[$0.a], points[$0.b])
            }
            if isFree { edges.append(edge) }
        }
        return edges
    }

    /// Se o grafo continua ligado depois de tirar quaisquer `removing` pontos.
    static func isConnected(_ edges: [GraphEdge], _ count: Int, removing: Int, without gone: Set<Int> = []) -> Bool {
        if removing > 0 {
            return (0..<count).allSatisfy { point in
                // Tira em ordem crescente, para não repetir grupos.
                point <= gone.max() ?? -1 || isConnected(edges, count, removing: removing - 1, without: gone.union([point]))
            }
        }
        var sets = DisjointSets(count: count), parts = count - gone.count
        for edge in edges where !gone.contains(edge.a) && !gone.contains(edge.b) && sets.join(edge.a, edge.b) { parts -= 1 }
        return parts == 1
    }

    /// Lugares igualmente espaçados em uma elipse. A conta usa só inteiros, para dar o mesmo resultado em qualquer máquina.
    private static func ring(_ count: Int) -> [UntanglePoint] {
        // Seno de 0 a 90 graus, de 5 em 5, em milésimos.
        let sines = [0, 87, 174, 259, 342, 423, 500, 574, 643, 707, 766, 819, 866, 906, 940, 966, 985, 996, 1000]
        /// Seno de um ângulo em décimos de grau.
        func sine(_ angle: Int) -> Int {
            let turn = ((angle % 3600) + 3600) % 3600, half = turn % 1800
            let rise = half > 900 ? 1800 - half : half, step = rise / 50, rest = rise % 50
            let value = rest == 0 ? sines[step] : sines[step] + (sines[step + 1] - sines[step]) * rest / 50
            return turn < 1800 ? value : -value
        }
        return (0..<count).map { index in
            let angle = 3600 * index / count
            return UntanglePoint(
                UntangleBoard.width / 2 + sine(angle + 900) * 600 / 1000, UntangleBoard.height / 2 + sine(angle) * 430 / 1000)
        }
    }
}
