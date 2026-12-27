import HoneycombRules
import SuiteCore
import SuiteTestSupport
import Testing

private typealias Rules = HoneycombRules

private func plain(_ terrain: Terrain) -> HexTile { HexTile(sides: Array(repeating: terrain, count: 6)) }

private func board(_ placed: [(HexCell, HexTile)], next: HexTile, remaining: Int = 5) -> HoneycombState {
    HoneycombState(tiles: placed, queue: [next, next], remaining: remaining)
}

private let middle = HexCell(0, 0)

/// Um número por terreno, de 0 a 4.
private func code(_ tile: HexTile) -> String { tile.sides.map { "\($0.rawValue)" }.joined() }

@Suite struct HoneycombTests {
    @Test func seedIsStableForever() throws {
        let state = try Rules.newGame(options: HoneycombOptions(), seed: 7)
        #expect((state.tiles + state.queue).map(code) == ["003333", "222222", "000002"])
        #expect(state.remaining == 35)
    }

    @Test func everyTerrainSitsOnAdjacentSides() throws {
        for seed in UInt64(1)...300 {
            let state = try Rules.newGame(options: HoneycombOptions(), seed: seed)
            for tile in state.tiles + state.queue {
                let changes = (0..<6).count { tile.sides[$0] != tile.sides[($0 + 1) % 6] }
                #expect(changes == (Set(tile.sides).count == 1 ? 0 : Set(tile.sides).count))
                if let quest = tile.quest { #expect(tile.sides.contains(quest.terrain)) }
            }
        }
    }

    @Test func turningMovesTheSidesAroundTheClock() {
        let tile = HexTile(sides: [.forest, .meadow, .meadow, .meadow, .meadow, .meadow])
        // O lado leste, girado uma vez no relógio, vai para o sudeste.
        #expect(tile.turned(1).sides.firstIndex(of: .forest) == 5)
        #expect(tile.turned(1).turned(5) == tile)
    }

    @Test func eachMatchingSideScores() throws {
        let start = board([(middle, plain(.forest))], next: plain(.forest))
        let good = try #require(Rules.applying(HexMove(HexCell(1, 0)), to: start))
        #expect(good.score == 10 && good.remaining == 4)
        let bad = try #require(Rules.applying(
            HexMove(HexCell(1, 0)), to: board([(middle, plain(.lake))], next: plain(.forest))))
        #expect(bad.score == 0)
    }

    @Test func onlyFreeCellsTouchingTheLandscapeAccept() {
        let state = board([(middle, plain(.forest))], next: plain(.forest))
        #expect(Rules.applying(HexMove(middle), to: state) == nil)
        #expect(Rules.applying(HexMove(HexCell(2, 0)), to: state) == nil)
        #expect(Rules.applying(HexMove(HexCell(1, 0), turns: 6), to: state) == nil)
        #expect(state.openCells.count == 6)
    }

    @Test func closingARingIsPerfectAndGivesATile() throws {
        var placed = [(middle, plain(.field))]
        for side in 0..<5 { placed.append((middle.neighbor(side), plain(.field))) }
        let state = board(placed, next: plain(.field), remaining: 2)
        let done = try #require(Rules.applying(HexMove(middle.neighbor(5)), to: state))
        // Três lados combinam, e o meio fica cercado.
        #expect(done.score == 30 + 60 && done.remaining == 2)
        #expect(done.tile(at: middle)?.isPerfect == true)
    }

    @Test func aRequestCountsOnlyJoinedTiles() throws {
        var asking = plain(.village)
        asking.quest = Quest(terrain: .village, target: 3)
        let state = board(
            [(middle, asking), (HexCell(1, 0), plain(.village))], next: plain(.village), remaining: 1)
        let done = try #require(Rules.applying(HexMove(HexCell(2, 0)), to: state))
        #expect(done.tile(at: middle)?.quest?.isDone == true)
        #expect(done.score == 10 + 100 && done.remaining == 3 && Rules.status(of: done) == .playing)
        // Uma borda de lago no caminho não liga.
        let apart = board(
            [(middle, asking), (HexCell(1, 0), plain(.lake))], next: plain(.village))
        #expect(Rules.applying(HexMove(HexCell(2, 0)), to: apart)?.tile(at: middle)?.quest?.isDone == false)
    }

    @Test func theGameEndsWithTheStack() throws {
        let state = board([(middle, plain(.meadow))], next: plain(.lake), remaining: 1)
        let done = try #require(Rules.applying(HexMove(HexCell(1, 0)), to: state))
        #expect(Rules.status(of: done) == .finished(.lost))
        #expect(Rules.applying(HexMove(HexCell(2, 0)), to: done) == nil)
    }

    @Test func randomGamesEndAndSurviveSaving() throws {
        for seed in UInt64(1)...40 {
            let match = try checkRules(
                Rules.self, options: HoneycombOptions(length: .short), seed: seed, maxMoves: 400,
                choose: { state, random in
                    random.element(of: state.openCells).map { HexMove($0, turns: random.int(below: 6)) }
                },
                invariant: { state in
                    #expect(Set(state.cells).count == state.cells.count && state.tiles.count == state.cells.count)
                    #expect(state.queue.count == 2 && state.remaining >= 0)
                })
            #expect(match.status.isFinished)
        }
    }
}
