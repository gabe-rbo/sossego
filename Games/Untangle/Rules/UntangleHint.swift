import SuiteCore

/// O próximo movimento de um caminho que chega a um desenho sem cruzamentos.
public struct UntangleHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Só movimentos que diminuem os cruzamentos bastam daqui até o fim.
        case fewerTangles
        /// Monta, ponto a ponto, um desenho que se sabe sem cruzamentos.
        case rebuild
    }

    public let reason: Reason
    public let move: UntangleMove
    public let explanation: String
}

extension UntangleRules {
    /// Devolve `nil` se a partida está resolvida.
    ///
    /// Seguir as dicas uma após a outra sempre leva ao fim. Se a descida até zero existe, cada dica é o primeiro passo dela, e os
    /// cruzamentos diminuem sempre. Se não existe, cada dica põe mais um ponto no lugar do desenho de referência.
    public static func hint(for state: UntangleState) -> UntangleHint? {
        let before = state.tangles.count
        guard before > 0 else { return nil }
        let incident = state.board.incident

        // Desce sempre pelo melhor movimento, até zero ou até emperrar.
        var trial = state, first: UntangleMove?, afterFirst = 0, left = before
        while left > 0, !Task.isCancelled, let (move, count) = bestMove(trial, incident, left) {
            trial = applying(move, to: trial)!
            left = count
            if first == nil { (first, afterFirst) = (move, count) }
        }
        if left == 0, let first {
            return UntangleHint(
                reason: .fewerTangles, move: first,
                explanation: "Leve este ponto para o lugar marcado: "
                    + (afterFirst == 0 ? "não sobra nenhum cruzamento." : "os cruzamentos caem de \(before) para \(afterFirst)."))
        }

        // Espelhar a referência também dá um desenho sem cruzamentos: escolhe o mais adiantado.
        let (width, height) = (UntangleBoard.width, UntangleBoard.height)
        let targets = [(false, false), (true, false), (false, true), (true, true)].map { flipsX, flipsY in
            state.board.reference.map { UntanglePoint(flipsX ? width - $0.x : $0.x, flipsY ? height - $0.y : $0.y) }
        }
        func merit(_ target: [UntanglePoint]) -> (Int, Int) {
            (zip(target, state.points).count { $0 == $1 }, -zip(target, state.points).reduce(0) { $0 + $1.0.squaredDistance(to: $1.1) })
        }
        let target = targets.max { merit($0) < merit($1) }!
        let moves = state.points.indices.filter { state.points[$0] != target[$0] }.map { point in
            let move = UntangleMove(point, to: target[point])
            return (move: move, count: applying(move, to: state)!.tangles.count)
        }
        guard let best = moves.min(by: { $0.count < $1.count }) else { return nil }
        return UntangleHint(
            reason: .rebuild, move: best.move,
            explanation: "Este é o lugar deste ponto em um desenho sem cruzamentos. "
                + (best.count > before ? "Por enquanto os cruzamentos sobem de \(before) para \(best.count), mas eles caem quando os outros pontos chegam."
                    : best.count == before ? "Por enquanto os cruzamentos não mudam, mas eles caem quando os outros pontos chegam."
                    : "Os cruzamentos caem de \(before) para \(best.count)."))
    }

    /// O movimento de um ponto só que mais diminui os cruzamentos, com o novo total.
    private static func bestMove(_ state: UntangleState, _ incident: [[Int]], _ before: Int) -> (UntangleMove, Int)? {
        let edges = state.board.edges
        /// Os casos em que este ponto, neste lugar, tem parte.
        func share(_ point: Int, at place: UntanglePoint, limit: Int) -> Int {
            var count = 0
            let mine = incident[point].map { state.points[state.board.other($0, from: point)] }
            for (index, edge) in edges.enumerated() where edge.a != point && edge.b != point {
                let (a, b) = (state.points[edge.a], state.points[edge.b])
                if UntangleGeometry.isNear(place, a, b, radius: UntangleBoard.radius) { count += 1 }
                for (spoke, end) in zip(incident[point], mine) where spoke != index {
                    let other = state.board.other(spoke, from: point)
                    if other != edge.a, other != edge.b, UntangleGeometry.crosses(place, end, a, b) { count += 1 }
                }
                if count >= limit { return count }
            }
            for (spoke, end) in zip(incident[point], mine) {
                let other = state.board.other(spoke, from: point)
                if place.squaredDistance(to: end) < UntangleBoard.radius * UntangleBoard.radius * 4 { count += 1 }
                for index in state.points.indices where index != point && index != other {
                    if UntangleGeometry.isNear(state.points[index], place, end, radius: UntangleBoard.radius) { count += 1 }
                }
            }
            return count
        }

        var best: (move: UntangleMove, gain: Int, reach: Int)?
        for point in state.points.indices {
            let now = share(point, at: state.points[point], limit: .max)
            guard now > best?.gain ?? 0 else { continue }
            for place in places(for: point, state, incident) where place != state.points[point] {
                let wanted = best?.gain ?? 1
                let gain = now - share(point, at: place, limit: now - wanted + 1)
                // Entre movimentos iguais, o mais curto.
                let reach = place.squaredDistance(to: state.points[point])
                if gain >= 1, (gain, -reach) > (best?.gain ?? 0, -(best?.reach ?? 0)) {
                    best = (UntangleMove(point, to: place), gain, reach)
                }
            }
        }
        return best.map { ($0.move, before - $0.gain) }
    }

    /// Uma malha pela mesa e o centro dos pontos ligados a este.
    private static func places(for point: Int, _ state: UntangleState, _ incident: [[Int]]) -> [UntanglePoint] {
        let around = incident[point].map { state.points[state.board.other($0, from: point)] }
        let center = UntanglePoint(around.reduce(0) { $0 + $1.x } / around.count, around.reduce(0) { $0 + $1.y } / around.count)
        return [center] + stride(from: 50, through: UntangleBoard.height - 50, by: 75).flatMap { y in
            stride(from: 50, through: UntangleBoard.width - 50, by: 65).map { UntanglePoint($0, y) }
        }
    }
}
