import Foundation
import GraphKit
import SuiteCore
import SuiteTestSupport
import Testing
@testable import UntangleRules

private let allOptions = UntangleSize.allCases.flatMap { size in
    UntangleDifficulty.allCases.map { UntangleOptions(size: size, difficulty: $0) }
}

/// Referência independente: resolve o encontro das duas retas em frações exatas, em vez de comparar lados.
private func meet(_ a: UntanglePoint, _ b: UntanglePoint, _ c: UntanglePoint, _ d: UntanglePoint) -> Bool {
    let (rx, ry, sx, sy) = (b.x - a.x, b.y - a.y, d.x - c.x, d.y - c.y)
    let determinant = rx * sy - ry * sx
    guard determinant != 0 else { return false }
    let t = (c.x - a.x) * sy - (c.y - a.y) * sx, u = (c.x - a.x) * ry - (c.y - a.y) * rx
    func isInside(_ value: Int) -> Bool { determinant > 0 ? value > 0 && value < determinant : value < 0 && value > determinant }
    return isInside(t) && isInside(u)
}

/// Referência independente: a menor distância de um ponto ao segmento, pelo pé da perpendicular em ponto flutuante.
private func distance(_ p: UntanglePoint, _ a: UntanglePoint, _ b: UntanglePoint) -> Double {
    let (dx, dy) = (Double(b.x - a.x), Double(b.y - a.y)), length = dx * dx + dy * dy
    let t = length == 0 ? 0 : min(1, max(0, (Double(p.x - a.x) * dx + Double(p.y - a.y) * dy) / length))
    return hypot(Double(p.x) - Double(a.x) - t * dx, Double(p.y) - Double(a.y) - t * dy)
}

private func isPlain(_ points: [UntanglePoint], _ edges: [GraphEdge]) -> Bool {
    for (index, e) in edges.enumerated() {
        for f in edges.dropFirst(index + 1) where Set([e.a, e.b, f.a, f.b]).count == 4 {
            if meet(points[e.a], points[e.b], points[f.a], points[f.b]) { return false }
        }
        for p in points.indices where p != e.a && p != e.b && distance(points[p], points[e.a], points[e.b]) < 15.999 { return false }
        if distance(points[e.a], points[e.b], points[e.b]) < 31.999 { return false }
    }
    return true
}

@Suite struct UntangleGeometryTests {
    @Test func matchesTheReference() {
        var random = SeededGenerator(seed: 9), crossings = 0, near = 0
        for round in 0..<200_000 {
            // Mesas pequenas trazem muitos casos de pontos alinhados e extremos encostados.
            let span = round % 2 == 0 ? 6 : 1000
            let p = (0..<4).map { _ in UntanglePoint(random.int(below: span + 1), random.int(below: span + 1)) }
            let isCrossing = UntangleGeometry.crosses(p[0], p[1], p[2], p[3])
            #expect(isCrossing == meet(p[0], p[1], p[2], p[3]), "\(p)")
            let radius = round % 2 == 0 ? 2 : 100, gap = distance(p[0], p[1], p[2])
            // Bem na fronteira o ponto flutuante não decide.
            if abs(gap - Double(radius)) > 1e-6 {
                #expect(UntangleGeometry.isNear(p[0], p[1], p[2], radius: radius) == (gap < Double(radius)), "\(p)")
            }
            crossings += isCrossing ? 1 : 0
            near += gap < Double(radius) ? 1 : 0
        }
        #expect(crossings > 10_000 && near > 10_000)
    }

    @Test func countsEveryTangle() {
        // Um quadrado com as duas diagonais: um cruzamento.
        let square = [UntanglePoint(100, 100), UntanglePoint(500, 100), UntanglePoint(500, 500), UntanglePoint(100, 500)]
        let edges = [GraphEdge(0, 1), GraphEdge(1, 2), GraphEdge(2, 3), GraphEdge(3, 0), GraphEdge(0, 2), GraphEdge(1, 3)]
        let tangles = UntangleTangles(of: square, edges)
        #expect(tangles.count == 1 && tangles.byEdge == [0, 0, 0, 0, 1, 1] && tangles.covered.isEmpty)
        // Um ponto em cima de uma ligação alheia, e dois pontos ligados um sobre o outro.
        let path = [GraphEdge(0, 1), GraphEdge(1, 2)]
        let line = UntangleTangles(of: [UntanglePoint(100, 100), UntanglePoint(500, 100), UntanglePoint(300, 110)], path)
        #expect(line.count == 1 && line.covered == [2])
        #expect(UntangleTangles(of: [UntanglePoint(100, 100), UntanglePoint(110, 100), UntanglePoint(300, 400)], path).count > 0)
    }
}

@Suite struct UntangleGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: UntangleOptions) throws {
        for seed in UInt64(0)..<12 {
            let state = try UntangleRules.newGame(options: options, seed: seed)
            let board = state.board, count = options.size.rawValue
            #expect(board.start.count == count && state.points == board.start)
            #expect(try UntangleRules.newGame(options: options, seed: seed) == state)
            // Há um desenho sem cruzamentos, conferido por outro caminho, e ele vence a partida.
            #expect(isPlain(board.reference, board.edges))
            #expect(UntangleRules.status(of: UntangleState(board: board, points: board.reference)!) == .finished(.solved))
            // Fórmula de Euler: um grafo planar simples tem no máximo 3n − 6 ligações.
            #expect(board.edges.count <= 3 * count - 6)
            #expect(state.tangles.count >= count, "começa embaraçado")
            #expect(state.tangles.covered.isEmpty, "sem pontos sobre ligações no começo")
            #expect(!isPlain(board.start, board.edges))
            #expect(abs(board.edges.count - count * options.difficulty.density / 10) <= 1)
            // Tirar um ponto (dois, no difícil) nunca separa o resto. Conferido com uma busca comum.
            func isWhole(_ gone: Set<Int>) -> Bool {
                var seen = gone, queue = [(0..<count).first { !gone.contains($0) }!]
                while let point = queue.popLast() {
                    guard seen.insert(point).inserted else { continue }
                    for edge in board.edges { if edge.a == point { queue.append(edge.b) } else if edge.b == point { queue.append(edge.a) } }
                }
                return seen.count == count
            }
            #expect((0..<count).allSatisfy { isWhole([$0]) })
            if options.difficulty == .hard { #expect((0..<count).allSatisfy { a in (0..<a).allSatisfy { isWhole([a, $0]) } }) }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try UntangleRules.newGame(options: UntangleOptions(size: .tiny, difficulty: .hard), seed: 42).board
        #expect(board.edges.map { "\($0.a)-\($0.b)" }.joined(separator: " ")
            == "0-3 3-5 1-5 1-3 0-6 3-4 4-7 1-6 2-7 2-4 2-3 1-7 5-7 3-6 0-4 2-5")
        #expect(board.start.map { "\($0.x),\($0.y)" }.joined(separator: " ")
            == "100,500 1300,500 700,930 1124,196 276,196 1124,804 700,70 276,804")
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try UntangleRules.newGame(options: UntangleOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try UntangleRules.newGame(options: UntangleOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `UNTANGLE_SAMPLES=100 scripts/jogos rules Untangle generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["UNTANGLE_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var tangles: [Int] = [], edges = 0
            let times = try (0..<samples).map { seed in
                var state: UntangleState?
                let time = try ContinuousClock().measure { state = try UntangleRules.newGame(options: options, seed: 1000 + UInt64(seed)) }
                tangles.append(state!.tangles.count)
                edges = state!.board.edges.count
                return time / .milliseconds(1)
            }.sorted()
            print("Desembaraçar \(options.size.title) \(options.difficulty.title): máx \(String(format: "%.1f", times.last!)) ms,",
                  "\(edges) ligações, cruzamentos de \(tangles.min()!) a \(tangles.max()!)")
        }
    }
}

@Suite struct UntangleRulesTests {
    @Test func followsTheRulesContract() throws {
        let options = UntangleOptions()
        let start = try UntangleRules.newGame(options: options, seed: 3)
        try checkRules(UntangleRules.self, options: options, seed: 3, choose: { state, random in
            UntangleMove(random.int(below: state.points.count), to: UntanglePoint(random.int(below: 1401), random.int(below: 1001)))
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect((UntangleRules.status(of: state) == .finished(.solved)) == isPlain(state.points, state.board.edges))
        })
    }

    @Test func movesAndVictory() throws {
        // Um quadrado com duas ligações trocadas.
        let good = [UntanglePoint(100, 100), UntanglePoint(500, 100), UntanglePoint(500, 500), UntanglePoint(100, 500)]
        let start = [good[0], good[2], good[1], good[3]]
        let edges = [GraphEdge(0, 1), GraphEdge(1, 2), GraphEdge(2, 3), GraphEdge(3, 0)]
        let state = UntangleState(board: try #require(UntangleBoard(edges: edges, start: start, reference: good)))
        #expect(UntangleRules.status(of: state) == .playing && state.tangles.count == 1)
        #expect(UntangleRules.applying(UntangleMove(4, to: good[0]), to: state) == nil)
        #expect(UntangleRules.applying(UntangleMove(0, to: UntanglePoint(-1, 0)), to: state) == nil)
        #expect(UntangleRules.applying(UntangleMove(0, to: UntanglePoint(0, 1001)), to: state) == nil)
        #expect(UntangleRules.applying(UntangleMove(0, to: start[0]), to: state) == nil, "nada muda")
        // Vence com um desenho diferente do de referência.
        let end = try #require(UntangleRules.applying(UntangleMove(1, to: UntanglePoint(300, 60)), to: state))
        #expect(UntangleRules.status(of: end) == .finished(.solved) && end.points != good)
        // Recusa grafos e desenhos de referência ruins.
        #expect(UntangleBoard(edges: edges, start: good, reference: start) == nil)
        #expect(UntangleBoard(edges: edges + [GraphEdge(1, 0)], start: start, reference: good) == nil)
        #expect(UntangleBoard(edges: [GraphEdge(0, 0)], start: start, reference: good) == nil)
        #expect(UntangleBoard(edges: [GraphEdge(0, 1)], start: start, reference: good) == nil, "pontos soltos")
    }

    @Test func rejectsBrokenSaves() throws {
        let state = try UntangleRules.newGame(options: UntangleOptions(size: .tiny), seed: 1)
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(UntangleState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        let place = "[\(state.points[0].x),\(state.points[0].y)]"
        for new in ["[1401,0]", "[5]"] {
            let broken = text.replacingOccurrences(of: place, with: new)
            #expect(broken != text)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(UntangleState.self, from: Data(broken.utf8)) }
        }
    }
}

@Suite struct UntangleHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheEnd(options: UntangleOptions) throws {
        var descents = 0, rebuilds = 0, slowest = Duration.zero
        for seed in UInt64(0)..<4 {
            var state = try UntangleRules.newGame(options: options, seed: seed), random = SeededGenerator(seed: seed)
            // Metade das partidas começa com alguns movimentos ao acaso.
            if seed % 2 == 1 {
                for point in state.points.indices where random.chance(1, in: 2) {
                    let place = UntanglePoint(random.int(below: 1401), random.int(below: 1001))
                    state = UntangleRules.applying(UntangleMove(point, to: place), to: state) ?? state
                }
            }
            var count = 0
            while true {
                var found: UntangleHint?
                slowest = max(slowest, ContinuousClock().measure { found = UntangleRules.hint(for: state) })
                guard let hint = found else { break }
                let before = state.tangles.count
                state = try #require(UntangleRules.applying(hint.move, to: state))
                if hint.reason == .fewerTangles {
                    descents += 1
                    #expect(state.tangles.count < before)
                } else { rebuilds += 1 }
                count += 1
                try #require(count < 400)
            }
            #expect(UntangleRules.status(of: state) == .finished(.solved) && isPlain(state.points, state.board.edges))
        }
        print("Desembaraçar \(options.size.title) \(options.difficulty.title): \(descents) descidas, \(rebuilds) de referência, dica mais lenta \(slowest)")
    }
}
