@testable import ContendaRules
import Testing

struct MapTests {
    static let worlds: [World] = [.innerSea, .twoShores]

    @Test func mapsAreConnected() {
        for world in Self.worlds {
            #expect(world.count == world.region.count && Set(world.names).count == world.count)
            #expect(world.regions.flatMap(\.territories) == Array(0..<world.count))
            for place in 0..<world.count {
                #expect(!world.neighbors[place].contains(place))
                for next in world.neighbors[place] { #expect(world.neighbors[next].contains(place)) }
            }
            func reached(_ places: Set<Int>) -> Set<Int> {
                var found: Set<Int> = [places.min()!], stack = Array(found)
                while let place = stack.popLast() {
                    for next in world.neighbors[place] where places.contains(next) && found.insert(next).inserted { stack.append(next) }
                }
                return found
            }
            #expect(reached(Set(0..<world.count)).count == world.count)
            for region in world.regions { #expect(reached(Set(region.territories)).count == region.territories.count, "\(region.name)") }
            // Nenhum barco liga terras que já encostam.
            for route in world.routes { #expect(!world.shape.touching.contains(route)) }
        }
    }

    /// O que está no papel é o que vale: nada parece vizinho sem ser, e cada tropa cabe na sua terra.
    @Test func drawingIsClear() {
        for world in Self.worlds {
            let shape = world.shape
            for pair in shape.doubtful(neighbors: world.neighbors) { #expect(pair[2] < 160, "\(world.names[pair[0]]) e \(world.names[pair[1]])") }
            for place in 0..<world.count {
                #expect(shape.territory(at: shape.centers[place]) == place)
                #expect(shape.clearance[place] >= 2.7, "\(world.names[place])")
                #expect(!shape.outlines[place].isEmpty)
            }
            // Contornos dentro do papel, sem pedaços cortados na borda.
            for point in shape.outlines.joined().joined() {
                #expect(point.x > 0.3 && point.y > 0.3 && point.x < shape.width - 0.3 && point.y < shape.height - 0.3)
            }
        }
    }

    /// As partidas salvas e as salas dependem de a vizinhança nunca mudar, em nenhuma máquina.
    @Test func neighborsAreStableForever() {
        func summary(_ world: World) -> UInt64 {
            var hash: UInt64 = 0xCBF2_9CE4_8422_2325
            for (place, others) in world.neighbors.enumerated() {
                for value in [place + 100] + others { hash = (hash ^ UInt64(value)) &* 0x100_0000_01B3 }
            }
            return hash
        }
        #expect(Self.worlds.map { $0.neighbors.joined().count / 2 } == [73, 39])
        #expect(Self.worlds.map(summary) == [12_265_193_862_744_669_192, 12_612_363_604_347_398_409])
    }
}
