@testable import TropeadaRules
import Testing

@Suite struct MapTests {
    private func distances(without skipped: Int? = nil) -> [[Int]] {
        TropeadaMap.towns.indices.map { start in
            var distance = Array(repeating: 999, count: TropeadaMap.towns.count)
            distance[start] = 0
            for _ in TropeadaMap.towns {
                for (index, trail) in TropeadaMap.trails.enumerated() where index != skipped {
                    distance[trail.to] = min(distance[trail.to], distance[trail.from] + trail.length)
                    distance[trail.from] = min(distance[trail.from], distance[trail.to] + trail.length)
                }
            }
            return distance
        }
    }

    @Test func ordersAreWorthTheirDistance() {
        let all = distances()
        for order in TropeadaMap.orders { #expect(order.points == all[order.from][order.to]) }
        #expect(TropeadaMap.orders.count == 36 && TropeadaMap.orders.count(where: \.isLong) == 8)
        #expect(Set(TropeadaMap.orders.map { [$0.from, $0.to] }).count == 36)
    }

    /// Fechar uma trilha qualquer nunca isola uma vila.
    @Test func noTrailIsABridge() {
        for trail in TropeadaMap.trails.indices {
            #expect(distances(without: trail).allSatisfy { $0.allSatisfy { $0 < 999 } })
        }
    }

    @Test func trailsAreFair() {
        let trails = TropeadaMap.trails
        for cargo in 0..<Load.cargos {
            let length = trails.filter { $0.cargo == cargo }.reduce(0) { $0 + $1.length }
            #expect((23...24).contains(length))
        }
        for (index, trail) in trails.enumerated() {
            #expect((1...5).contains(trail.length))
            guard let twin = trail.twin else { continue }
            #expect(trails[twin].twin == index && trails[twin].length == trail.length)
            #expect(trail.cargo == nil || trail.cargo != trails[twin].cargo)
        }
    }

    /// Trilhas só se encontram nas vilas.
    @Test func trailsDoNotCross() {
        func side(_ a: TropeadaMap.Town, _ b: TropeadaMap.Town, _ c: TropeadaMap.Town) -> Double {
            (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
        }
        let trails = TropeadaMap.trails, towns = TropeadaMap.towns
        for a in trails {
            for b in trails where Set([a.from, a.to, b.from, b.to]).count == 4 {
                let (p, q, r, s) = (towns[a.from], towns[a.to], towns[b.from], towns[b.to])
                #expect(!(side(p, q, r) * side(p, q, s) < 0 && side(r, s, p) * side(r, s, q) < 0))
            }
        }
    }
}
