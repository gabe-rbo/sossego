import ArcadeKit
import BlastRules
import SuiteCore
import Testing

private typealias Rules = BlastRules

private let size = Rules.size

private func cell(_ row: Int, _ column: Int) -> Int { size.index(GridPoint(row, column)) }

/// Uma rodada já começada, num chão sem nada, com duas pessoas nos lugares dados: assim nenhum computador mexe.
private func quiet(_ first: Int = cell(0, 0), _ second: Int = cell(10, 12)) -> BlastState {
    var options = BlastOptions()
    options.people = 2
    options.computers = 0
    var state = Rules.newGame(options: options, seed: 1)
    state.phase = .playing
    state.tiles = Array(repeating: .floor, count: size.count)
    state.tatus = [BlastTatu(cell: first), BlastTatu(cell: second)]
    return state
}

private func run(_ state: inout BlastState, _ ticks: Int) {
    for _ in 0..<ticks { Rules.tick(&state) }
}

private func burning(_ state: BlastState) -> Set<Int> {
    Set(state.flames.indices.filter { state.flames[$0] > 0 })
}

@Suite struct BlastTests {
    @Test func everyArenaIsSymmetricAndConnected() {
        for arena in BlastOptions.Arena.allCases {
            let rocks = BlastArena.rocks(arena)
            for index in 0..<size.count {
                let point = size.point(index)
                #expect(rocks[index] == rocks[cell(10 - point.row, point.column)])
                #expect(rocks[index] == rocks[cell(point.row, 12 - point.column)])
            }
            var seen: Set = [0], queue = [0]
            while let next = queue.popLast() {
                for other in GridDirection.allCases.compactMap({ Rules.neighbor(of: next, $0) })
                where !rocks[other] && seen.insert(other).inserted {
                    queue.append(other)
                }
            }
            #expect(seen.count == rocks.count { !$0 }, "\(arena)")
        }
    }

    /// Em qualquer canto e pedreira, há uma casa fora do alcance da primeira bomba a no máximo quatro passos.
    @Test func theFirstBombAlwaysHasAWayOut() {
        for arena in BlastOptions.Arena.allCases {
            for seed in 0..<50 as Range<UInt64> {
                var options = BlastOptions()
                options.arena = arena
                let state = Rules.newGame(options: options, seed: seed)
                for tatu in state.tatus {
                    let fire = Set(Rules.blast(from: tatu.cell, range: tatu.range, tiles: state.tiles) { _ in false })
                    var frontier = [tatu.cell], seen: Set = [tatu.cell]
                    for _ in 0..<4 {
                        frontier = frontier.flatMap { from in
                            GridDirection.allCases.compactMap { Rules.neighbor(of: from, $0) }
                        }.filter { state.tiles[$0] == .floor && seen.insert($0).inserted }
                    }
                    #expect(!seen.subtracting(fire).isEmpty, "\(arena) \(seed)")
                }
            }
        }
    }

    @Test func theBlastStopsAtRockAndAfterCratesAndBombs() {
        var tiles = [BlastTile](repeating: .floor, count: size.count)
        tiles[cell(5, 7)] = .rock
        tiles[cell(5, 4)] = .crate
        let fire = Set(Rules.blast(from: cell(5, 6), range: 3, tiles: tiles) { $0 == cell(3, 6) })
        #expect(fire == Set([cell(5, 6), cell(5, 5), cell(5, 4), cell(4, 6), cell(3, 6),
                             cell(6, 6), cell(7, 6), cell(8, 6)]))
    }

    @Test func aBombExplodesAfterTheFuseAndBombsChain() {
        var state = quiet(cell(10, 0))
        state.bombs = [
            BlastBomb(owner: 0, cell: cell(0, 0), timer: 10, range: 2),
            BlastBomb(owner: 0, cell: cell(0, 2), timer: 100, range: 2),
            BlastBomb(owner: 0, cell: cell(0, 4), timer: 100, range: 1),
        ]
        run(&state, 9)
        #expect(state.bombs.count == 3 && burning(state).isEmpty)
        run(&state, 1)
        #expect(state.bombs.isEmpty)
        #expect(burning(state).isSuperset(of: [cell(0, 0), cell(0, 1), cell(0, 3), cell(0, 5), cell(2, 2), cell(1, 4)]))
        #expect(!burning(state).contains(cell(0, 6)))
        run(&state, Rules.flameTicks)
        #expect(burning(state).isEmpty)
    }

    /// Duas bombas no mesmo caixote: ele cai, e o fogo de nenhuma passa dele.
    @Test func twoBlastsOnOneCrateDoNotGoThrough() {
        var state = quiet(cell(10, 0))
        state.tiles[cell(0, 2)] = .crate
        state.bombs = [
            BlastBomb(owner: 0, cell: cell(0, 0), timer: 1, range: 6),
            BlastBomb(owner: 1, cell: cell(0, 4), timer: 1, range: 6),
        ]
        run(&state, 1)
        #expect(state.tiles[cell(0, 2)] == .floor)
        #expect(burning(state).isSuperset(of: [cell(0, 1), cell(0, 2), cell(0, 3)]))
    }

    @Test func fireBurnsAnItemThatWasLyingThere() {
        var state = quiet(cell(10, 0))
        state.items[cell(0, 1)] = .powder
        state.bombs = [BlastBomb(owner: 0, cell: cell(0, 0), timer: 1)]
        run(&state, 1)
        #expect(state.items[cell(0, 1)] == nil)
    }

    @Test func aShellTakesOneBlast() {
        var state = quiet(cell(0, 1))
        state.tatus[0].shell = true
        state.bombs = [BlastBomb(owner: 1, cell: cell(0, 0), timer: 1)]
        run(&state, Rules.flameTicks + 1)
        #expect(state.tatus[0].isAlive && !state.tatus[0].shell)
        run(&state, Rules.shellTicks)
        state.bombs = [BlastBomb(owner: 1, cell: cell(0, 0), timer: 1)]
        run(&state, 1)
        #expect(!state.tatus[0].isAlive)
    }

    @Test func bothFallingTogetherIsADraw() {
        var state = quiet(cell(0, 0), cell(0, 2))
        state.bombs = [BlastBomb(owner: 0, cell: cell(0, 1), timer: 1)]
        run(&state, 1)
        #expect(state.alive.isEmpty && state.phase == .ending)
        run(&state, Rules.endingTicks)
        #expect(state.round == 2 && state.wins == [0, 0] && state.roundWinner == nil)
    }

    @Test func theLastOneStandingTakesTheRoundAndTheGame() {
        var options = BlastOptions()
        options.people = 2
        options.computers = 0
        options.wins = 1
        var state = Rules.newGame(options: options, seed: 1)
        run(&state, Rules.readyTicks)
        #expect(Rules.apply(.drop(player: 0), to: &state))
        run(&state, Rules.fuse + 1 + Rules.endingTicks)
        #expect(Rules.status(of: state) == .finished(.won(by: [Seat(1)])))
    }

    @Test func walkingGoesAtSpeedAndStopsAtWalls() {
        var state = quiet()
        state.tiles[cell(0, 3)] = .rock
        #expect(Rules.apply(.hold(player: 0, direction: .right), to: &state))
        run(&state, 10)
        #expect(state.tatus[0].x == 120 + 10 * 12 && state.tatus[0].y == 120)
        run(&state, 100)
        #expect(state.tatus[0].cell == cell(0, 2) && state.tatus[0].x == Rules.center(cell(0, 2)).x)
        // Para cima não há onde ir: fica na beira.
        #expect(Rules.apply(.hold(player: 0, direction: .up), to: &state))
        run(&state, 10)
        #expect(state.tatus[0].y == 120)
    }

    /// Meio passo abaixo da linha, virar para o lado primeiro alinha e depois segue.
    @Test func turningACornerDoesNotNeedPerfectAim() {
        var state = quiet()
        state.tiles[cell(1, 1)] = .rock
        state.tatus[0].y = 120 + 60
        _ = Rules.apply(.hold(player: 0, direction: .right), to: &state)
        run(&state, 30)
        #expect(state.tatus[0].y == 120 && state.tatus[0].x > 120)
    }

    /// Fora do meio da faixa e de cara para um caixote sem passagem, o tatu se ajeita e cava.
    @Test func aTatuOffCenterStillDigsAndKicks() {
        var state = quiet(cell(1, 0))
        state.tiles[cell(1, 1)] = .crate
        state.tiles[cell(0, 1)] = .rock
        state.tiles[cell(2, 1)] = .rock
        state.tatus[0].claws = 1
        state.tatus[0].y = Rules.center(cell(1, 0)).y + 60
        _ = Rules.apply(.hold(player: 0, direction: .right), to: &state)
        run(&state, Rules.digTicks + 10)
        #expect(state.tiles[cell(1, 1)] == .floor && state.tatus[0].claws == 0)

        var kicking = quiet(cell(1, 0))
        kicking.tiles[cell(0, 1)] = .rock
        kicking.tiles[cell(2, 1)] = .rock
        kicking.tatus[0].kick = true
        kicking.tatus[0].y = Rules.center(cell(1, 0)).y - 60
        kicking.bombs = [BlastBomb(owner: 1, cell: cell(1, 1), timer: 1000)]
        _ = Rules.apply(.hold(player: 0, direction: .right), to: &kicking)
        run(&kicking, 10)
        #expect(kicking.bombs[0].cell != cell(1, 1) || kicking.bombs[0].slide == .right)
    }

    @Test func theMiddleFloodsOneHouseAtATime() {
        let options = BlastOptions()
        let ticks = [cell(5, 5), cell(5, 7), cell(5, 6)].map { Rules.floodTick(of: $0, options: options) }
        #expect(ticks == [6900, 7050, 7200])
        #expect(Rules.floodTick(of: cell(0, 0), options: options) == 5400)
    }

    @Test func youCanLeaveYourBombButNotComeBack() {
        var state = quiet()
        #expect(Rules.apply(.drop(player: 0), to: &state))
        #expect(!Rules.apply(.drop(player: 0), to: &state))
        _ = Rules.apply(.hold(player: 0, direction: .right), to: &state)
        run(&state, 20)
        #expect(state.tatus[0].cell == cell(0, 1))
        _ = Rules.apply(.hold(player: 0, direction: .left), to: &state)
        run(&state, 20)
        #expect(state.tatus[0].cell == cell(0, 1))
    }

    @Test func aKickSendsTheBombUntilSomethingStopsIt() {
        var state = quiet()
        state.tatus[0].kick = true
        state.tiles[cell(0, 6)] = .crate
        state.bombs = [BlastBomb(owner: 1, cell: cell(0, 1), timer: 1000)]
        _ = Rules.apply(.hold(player: 0, direction: .right), to: &state)
        run(&state, 1)
        _ = Rules.apply(.hold(player: 0, direction: nil), to: &state)
        run(&state, 80)
        #expect(state.bombs[0].cell == cell(0, 5) && state.bombs[0].slide == nil)
        #expect(state.bombs[0].x == Rules.center(cell(0, 5)).x)
    }

    @Test func clawsDigThroughACrate() {
        var state = quiet()
        state.tiles[cell(0, 1)] = .crate
        state.tatus[0].claws = 1
        _ = Rules.apply(.hold(player: 0, direction: .right), to: &state)
        run(&state, Rules.digTicks - 1)
        #expect(state.tiles[cell(0, 1)] == .crate)
        run(&state, 2)
        #expect(state.tiles[cell(0, 1)] == .floor && state.tatus[0].claws == 0)
    }

    @Test func anItemGoesToWhoeverIsNearerAndStaysOnATie() {
        var state = quiet(cell(0, 0), cell(0, 2))
        state.items[cell(0, 1)] = .satchel
        state.tatus[0].x = 250
        state.tatus[1].x = 470
        run(&state, 1)
        #expect(state.items[cell(0, 1)] == .satchel)
        state.tatus[0].x = 300
        run(&state, 1)
        #expect(state.items[cell(0, 1)] == nil && state.tatus[0].capacity == 2 && state.tatus[1].capacity == 1)
    }

    @Test func clickingWalksAroundWalls() {
        var state = quiet()
        state.tiles[cell(0, 1)] = .rock
        state.tiles[cell(1, 1)] = .rock
        #expect(Rules.apply(.go(player: 0, cell: cell(0, 2)), to: &state))
        run(&state, 200)
        #expect(state.tatus[0].x == Rules.center(cell(0, 2)).x && state.tatus[0].y == 120)
        #expect(state.tatus[0].goal == nil)
    }

    @Test func theRainFloodsFromTheEdgeUntilNoOneIsLeft() {
        var state = quiet(cell(5, 6), cell(0, 0))
        state.options.seconds = 20
        state.clock = 20 * 60 - 1
        run(&state, 1)
        #expect(state.tiles[cell(0, 5)] == .water && state.tiles[cell(1, 1)] == .floor)
        #expect(!state.tatus[1].isAlive && state.tatus[0].isAlive)
        #expect(state.phase == .ending)
        run(&state, Rules.ringTicks * 5)
        #expect(state.round >= 2)
    }

    /// Ações ao acaso nos dois lugares de pessoa: a partida é determinística, salva e nunca fica impossível.
    @Test(arguments: [3, 11, 29] as [UInt64])
    func randomPlayKeepsEveryInvariant(seed: UInt64) throws {
        var options = BlastOptions()
        options.people = 2
        options.computers = 2
        options.seconds = 30
        try checkRealtime(
            Rules.self, options: options, seed: seed, ticks: 6000,
            input: { _, random in
                guard random.int(below: 8) == 0 else { return nil }
                let player = random.int(below: 2)
                if random.int(below: 5) == 0 { return .drop(player: player) }
                return .hold(player: player, direction: random.element(of: GridDirection.allCases))
            },
            invariant: { state in
                #expect(Set(state.bombs.map(\.cell)).count == state.bombs.count)
                for (seat, tatu) in state.tatus.enumerated() {
                    #expect(tatu.x % Rules.unit == 120 || tatu.y % Rules.unit == 120)
                    if tatu.isAlive { #expect(state.tiles[tatu.cell] == .floor) }
                    #expect(state.bombs.count { $0.owner == seat } <= tatu.capacity)
                }
                #expect(state.bombs.allSatisfy { state.tiles[$0.cell] == .floor })
            })
    }
}
