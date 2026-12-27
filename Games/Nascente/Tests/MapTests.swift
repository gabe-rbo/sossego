@testable import NascenteRules
import SuiteCore
import SuiteTestSupport
import Testing

struct MapTests {
    @Test func gridIsConsistent() {
        for size in NascenteOptions.Size.allCases {
            let grid = size.grid
            #expect(grid.count <= 192)
            for tile in 0..<grid.count {
                #expect(Set(grid.neighbors[tile]) == Set((0..<grid.count).filter { grid.distance(tile, $0) == 1 }))
                #expect(grid.disk(tile, 0) == [tile])
                for side in 0..<6 { if let next = grid.neighbor(tile, side: side) { #expect(grid.neighbor(next, side: (side + 3) % 6) == tile) } }
            }
            // Dentro do mapa, um raio de 2 tem 19 casas.
            #expect(grid.disk(grid.width * 4 + grid.width / 2, 2).count == 19)
        }
    }

    @Test func tileSetHoldsEveryTile() {
        var set = TileSet()
        for tile in stride(from: 0, to: 170, by: 7) { #expect(set.insert(tile) && !set.insert(tile)) }
        #expect((0..<170).filter(set.contains) == Array(stride(from: 0, to: 170, by: 7)))
        #expect(TileSet(all: 170).count == 170)
    }

    @Test func startsAreAlike() throws {
        for size in NascenteOptions.Size.allCases {
            for players in NascenteOptions.playerRange {
                for seed in 0..<25 {
                    var options = NascenteOptions()
                    (options.size, options.players) = (size, players)
                    let state = try Rules.newGame(options: options, seed: UInt64(seed)), grid = options.grid
                    let springs = state.goods.indices.filter { state.goods[$0] == .spring }, sites = springs + state.villages.map(\.tile)
                    #expect(state.villages.count == players && springs.count >= players)
                    for (index, a) in sites.enumerated() { for b in sites[(index + 1)...] { #expect(grid.distance(a, b) >= 3) } }
                    for capital in state.villages {
                        let around = grid.neighbors[capital.tile]
                        #expect(around.map { state.goods[$0].rawValue }.sorted() == [.none, .fruit, .game, .fish, .soil, .ore].map(\Goods.rawValue).sorted())
                        #expect(springs.contains { grid.distance($0, capital.tile) == 3 })
                    }
                    // A nascente de cada um está mais perto dele que dos outros.
                    for capital in state.villages {
                        #expect(springs.contains { spring in state.villages.allSatisfy { $0 == capital ? grid.distance($0.tile, spring) == 3 : grid.distance($0.tile, spring) > 3 } })
                    }
                    for spring in springs { #expect(grid.neighbors[spring].count { state.goods[$0] != .none } >= 2) }
                    // Sem subir a serra, anda-se de qualquer vila a qualquer outra.
                    var reached: Set = [sites[0]], queue = [sites[0]]
                    while let tile = queue.popLast() {
                        for next in grid.neighbors[tile] where [.field, .wood].contains(state.terrain[next]) && reached.insert(next).inserted { queue.append(next) }
                    }
                    #expect(reached.isSuperset(of: sites))
                    for seat in state.seats { #expect(state.food[seat] == 7 + (seat - state.first + players) % players) }
                }
            }
        }
    }

    /// O caso mais apertado nunca pode ficar sem mapa.
    @Test func smallMapsAlwaysFit() throws {
        var options = NascenteOptions()
        (options.size, options.players) = (.small, 4)
        for seed in 1000..<1300 { #expect(try Rules.newGame(options: options, seed: UInt64(seed)).villages.count == 4) }
    }

    @Test func seedIsStableForever() throws {
        let state = try Rules.newGame(options: .init(), seed: 7)
        #expect(state.villages.map(\.tile) == [20, 115, 122])
        #expect(state.first == 2 && state.origin == [2, 0, 1])
        #expect(state.terrain.prefix(28).map(\.rawValue) == [2, 2, 2, 4, 4, 3, 1, 4, 1, 1, 1, 1, 2, 2, 2, 1, 4, 4, 3, 1, 1, 2, 1, 1, 1, 1, 1, 1])
    }
}
