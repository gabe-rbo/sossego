import SuiteCore

/// Favo: encaixe hexágonos de paisagem, combine as bordas e atenda aos pedidos.
public enum HoneycombRules: GameRules {
    public typealias Options = HoneycombOptions
    public typealias State = HoneycombState
    public typealias Move = HexMove

    public static let rulesVersion = 1
    public static let defaultOptions = HoneycombOptions()

    public static let matchPoints = 10
    public static let perfectPoints = 60
    public static let perfectTiles = 1
    public static let questPoints = 100
    public static let questTiles = 3

    public static func newGame(options: HoneycombOptions, seed: UInt64) throws -> HoneycombState {
        var state = HoneycombState(tiles: [], queue: [], remaining: options.length.tiles, seed: seed)
        var first = draw(&state.random, placed: 0)
        first.quest = nil
        state.cells = [HexCell(0, 0)]
        state.tiles = [first]
        state.queue = [draw(&state.random, placed: 1), draw(&state.random, placed: 2)]
        return state
    }

    public static func status(of state: HoneycombState) -> GameStatus {
        state.remaining == 0 ? .finished(.lost) : .playing
    }

    public static func applying(_ move: HexMove, to state: HoneycombState) -> HoneycombState? {
        guard let current = state.current, (0..<6).contains(move.turns), isOpen(move.cell, in: state) else {
            return nil
        }
        var next = state
        next.cells.append(move.cell)
        next.tiles.append(current.turned(move.turns))
        next.remaining -= 1

        let index = Dictionary(uniqueKeysWithValues: next.cells.enumerated().map { ($0.element, $0.offset) })
        let placed = next.tiles.count - 1
        for side in 0..<6 {
            guard let other = index[move.cell.neighbor(side)] else { continue }
            if next.tiles[placed].sides[side] == next.tiles[other].sides[(side + 3) % 6] {
                next.score += matchPoints
            }
        }
        // Só a peça nova e as vizinhas podem ter acabado de se completar.
        for number in [placed] + (0..<6).compactMap({ index[move.cell.neighbor($0)] })
        where !next.tiles[number].isPerfect && isSurroundedAndMatching(number, in: next, index: index) {
            next.tiles[number].isPerfect = true
            next.score += perfectPoints
            next.remaining += perfectTiles
        }
        for number in next.tiles.indices {
            guard let quest = next.tiles[number].quest, !quest.isDone,
                  region(of: quest.terrain, from: number, in: next, index: index).count >= quest.target
            else { continue }
            next.tiles[number].quest?.isDone = true
            next.score += questPoints
            next.remaining += questTiles
        }
        next.queue.removeFirst()
        next.queue.append(draw(&next.random, placed: next.tiles.count + 1))
        return next
    }

    public static func isOpen(_ cell: HexCell, in state: HoneycombState) -> Bool {
        cell.ring <= HoneycombState.radius && state.tile(at: cell) == nil
            && (0..<6).contains { state.tile(at: cell.neighbor($0)) != nil }
    }

    private static func isSurroundedAndMatching(
        _ number: Int, in state: HoneycombState, index: [HexCell: Int]
    ) -> Bool {
        (0..<6).allSatisfy { side in
            guard let other = index[state.cells[number].neighbor(side)] else { return false }
            return state.tiles[number].sides[side] == state.tiles[other].sides[(side + 3) % 6]
        }
    }

    /// As peças ligadas a esta por um terreno: a borda dos dois lados precisa ser dele.
    static func region(
        of terrain: Terrain, from start: Int, in state: HoneycombState, index: [HexCell: Int]
    ) -> [Int] {
        guard state.tiles[start].sides.contains(terrain) else { return [] }
        var found = [start]
        var seen: Set = [start]
        var next = 0
        while next < found.count {
            let number = found[next]
            next += 1
            for side in 0..<6 where state.tiles[number].sides[side] == terrain {
                guard let other = index[state.cells[number].neighbor(side)],
                      state.tiles[other].sides[(side + 3) % 6] == terrain, seen.insert(other).inserted
                else { continue }
                found.append(other)
            }
        }
        return found
    }

    /// Quantas peças o pedido da peça `number` já juntou.
    public static func progress(of number: Int, in state: HoneycombState) -> Int {
        guard let quest = state.tiles[number].quest else { return 0 }
        let index = Dictionary(uniqueKeysWithValues: state.cells.enumerated().map { ($0.element, $0.offset) })
        return region(of: quest.terrain, from: number, in: state, index: index).count
    }

    // MARK: Peças

    /// Uma peça de um a três terrenos, cada um em lados seguidos. Uma em cada cinco traz um pedido.
    static func draw(_ random: inout SeededGenerator, placed: Int) -> HexTile {
        let roll = random.int(below: 100)
        let parts = roll < 30 ? 1 : roll < 80 ? 2 : 3
        var terrains: [Terrain] = []
        while terrains.count < parts {
            // A campina é a mais comum, e o lago, o mais raro.
            let pick = random.int(below: 100)
            let terrain: Terrain =
                pick < 30 ? .meadow : pick < 54 ? .forest : pick < 72 ? .village : pick < 90 ? .field : .lake
            if !terrains.contains(terrain) { terrains.append(terrain) }
        }
        // Onde cada parte termina, contando a partir de um lado sorteado.
        var cuts = Array(random.shuffled(1...5).prefix(parts - 1)).sorted()
        cuts.append(6)
        let start = random.int(below: 6)
        var sides = Array(repeating: Terrain.meadow, count: 6)
        var part = 0
        for step in 0..<6 {
            if step == cuts[part] { part += 1 }
            sides[(start + step) % 6] = terrains[part]
        }
        var tile = HexTile(sides: sides)
        let wanted = terrains.filter { $0 != .meadow }
        if !wanted.isEmpty, random.chance(1, in: 5) {
            tile.quest = Quest(terrain: wanted[random.int(below: wanted.count)],
                               target: 4 + random.int(below: 3) + min(4, placed / 15))
        }
        return tile
    }
}
