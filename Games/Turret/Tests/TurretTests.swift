import ArcadeKit
import SuiteCore
import Testing
import TurretRules

private typealias Rules = TurretRules

/// Uma torre com a pedra dada no alto e as casas que o teste quiser.
private func tower(_ shape: TurretShape, x: Int = 0, y: Int = 0) -> TurretState {
    var state = Rules.newGame(options: TurretOptions(), seed: 1)
    state.stone = TurretStone(shape: shape, x: x, y: y)
    return state
}

private func run(_ state: inout TurretState, _ ticks: Int) {
    for _ in 0..<ticks { Rules.tick(&state) }
}

private func fill(_ state: inout TurretState, row: Int, except gaps: Set<Int>) {
    for column in 0..<state.width where !gaps.contains(column) {
        state.cells[row * state.width + column] = TurretCell(stone: 0)
    }
}

private func occupied(_ state: TurretState) -> Int { state.cells.count { $0 != nil } }

/// Vizinhas ligadas pertencem à mesma pedra e apontam uma para a outra.
private func linksAgree(_ state: TurretState) -> Bool {
    (0..<TurretState.height).allSatisfy { row in
        (0..<state.width).allSatisfy { column in
            guard let cell = state.cell(column: column, row: row) else { return true }
            if cell.links.contains(.right) {
                guard let other = state.cell(column: state.wrapped(column + 1), row: row),
                      other.stone == cell.stone, other.links.contains(.left) else { return false }
            }
            if cell.links.contains(.down) {
                guard row + 1 < TurretState.height, let other = state.cell(column: column, row: row + 1),
                      other.stone == cell.stone, other.links.contains(.up) else { return false }
            }
            return true
        }
    }
}

/// Escolhe o giro e a coluna que deixam a torre mais baixa e com menos buracos.
private func place(_ state: inout TurretState) {
    var best: (value: Int, state: TurretState)?
    for turns in 0..<4 {
        for column in 0..<state.width {
            var trial = state
            for _ in 0..<turns { _ = Rules.apply(.rotate(clockwise: true), to: &trial) }
            _ = Rules.apply(.aim(column), to: &trial)
            _ = Rules.apply(.drop, to: &trial)
            var holes = 0, weight = 0
            for x in 0..<trial.width {
                var covered = false
                for row in 0..<TurretState.height {
                    if trial.cell(column: x, row: row) != nil {
                        covered = true
                        weight += TurretState.height - row
                    } else if covered {
                        holes += 1
                    }
                }
            }
            let value = (trial.courses - state.courses) * 60 - holes * 25 - weight - (trial.isOver ? 100_000 : 0)
            if best == nil || value > best!.value { best = (value, trial) }
        }
    }
    state = best!.state
}

@Suite struct TurretTests {
    @Test func seedIsStableForever() {
        var state = Rules.newGame(options: TurretOptions(), seed: 7)
        var shapes: [TurretShape] = []
        for _ in 0..<6 {
            shapes.append(state.stone.shape)
            _ = Rules.apply(.drop, to: &state)
        }
        #expect(shapes == [.block, .beam, .tee, .tee, .tee, .tee])
    }

    @Test func aTapMovesAtOnceAndHoldingRepeats() {
        var state = tower(.pair, x: 5)
        _ = Rules.apply(.hold(1), to: &state)
        #expect(state.stone.x == 6)
        _ = Rules.apply(.hold(0), to: &state)
        run(&state, 30)
        #expect(state.stone.x == 6)
        _ = Rules.apply(.hold(-1), to: &state)
        run(&state, 11)
        #expect(state.stone.x == 5)
        run(&state, 9)
        #expect(state.stone.x == 2)
    }

    @Test func theTowerGoesAround() {
        var state = tower(.beam, x: 0)
        _ = Rules.apply(.hold(-1), to: &state)
        #expect(state.stone.x == 11)
        _ = Rules.apply(.drop, to: &state)
        let bottom = TurretState.height - 1
        for column in [11, 0, 1] { #expect(state.cell(column: column, row: bottom) != nil) }
        #expect(state.cell(column: 11, row: bottom)!.links == .right)
        #expect(linksAgree(state))
    }

    @Test func pointingTakesTheShortWayAndStopsAtObstacles() {
        var state = tower(.beam, x: 0)
        #expect(Rules.apply(.aim(10), to: &state) && state.stone.x == 9)
        state = tower(.pair, x: 2)
        state.cells[5] = TurretCell(stone: 0)
        _ = Rules.apply(.aim(7), to: &state)
        #expect(state.stone.x == 3)
    }

    @Test func rotationKeepsTheStoneWhole() {
        for shape in TurretShape.allCases {
            var state = tower(shape, x: 11, y: 4)
            let size = state.stone.cells.count
            for _ in 0..<4 { #expect(Rules.apply(.rotate(clockwise: true), to: &state)) }
            #expect(Set(state.stone.cells) == Set(TurretStone(shape: shape, x: 0, y: 0).cells))
            _ = Rules.apply(.rotate(clockwise: false), to: &state)
            #expect(state.stone.cells.count == size && Rules.fits(state.stone, moved: 0, 0, in: state))
        }
    }

    @Test func rotationNeverEntersTheFloorOrAStone() {
        var state = tower(.beam, x: 4, y: TurretState.height - 1)
        #expect(Rules.apply(.rotate(clockwise: true), to: &state))
        #expect(state.stone.y + state.stone.height <= TurretState.height)
        #expect(Rules.fits(state.stone, moved: 0, 0, in: state))
    }

    @Test func spinningCannotHoldTheStoneForever() {
        for shape in TurretShape.allCases {
            for every in [1, 10, 30] {
                var state = tower(shape, x: 4)
                state.stone.y = TurretState.height - state.stone.height
                var ticks = 0
                while state.count == 1, ticks < 3_000 {
                    if ticks % every == 0 { _ = Rules.apply(.rotate(clockwise: true), to: &state) }
                    Rules.tick(&state)
                    ticks += 1
                }
                #expect(state.count == 2 && ticks < 900, "\(shape) a cada \(every)")
            }
        }
    }

    @Test func theNextStoneGoesWhereThePointerIs() {
        var state = tower(.pair, x: 5)
        _ = Rules.apply(.aim(2), to: &state)
        for _ in 0..<2 {
            #expect(state.stone.x == state.wrapped(2 - (state.stone.width - 1) / 2))
            _ = Rules.apply(.drop, to: &state)
        }
        // Mexer pelo teclado esquece o ponteiro.
        _ = Rules.apply(.hold(1), to: &state)
        _ = Rules.apply(.hold(0), to: &state)
        _ = Rules.apply(.drop, to: &state)
        #expect(state.stone.x == (state.width - state.stone.width) / 2)
    }

    @Test func fullCoursesLeaveAndWhatIsAboveComesDown() {
        var state = tower(.beam, x: 0)
        _ = Rules.apply(.rotate(clockwise: true), to: &state)
        let column = state.stone.x
        let bottom = TurretState.height - 1
        fill(&state, row: bottom, except: [column])
        fill(&state, row: bottom - 1, except: [column])
        _ = Rules.apply(.drop, to: &state)
        #expect(state.courses == 2 && state.score == Rules.points[2])
        // Sobra a casa de cima da trave, que desceu duas fiadas e já não continua para baixo.
        #expect(occupied(state) == 1 && state.cell(column: column, row: bottom)!.links.isEmpty)
    }

    @Test func aBlockedEntranceEndsTheGame() {
        var state = tower(.pair, x: 0)
        for row in 1..<TurretState.height { fill(&state, row: row, except: [0]) }
        for column in 1..<state.width { state.cells[column] = TurretCell(stone: 0) }
        _ = Rules.apply(.drop, to: &state)
        #expect(state.isOver && Rules.status(of: state) == .finished(.lost))
        #expect(!Rules.apply(.hold(1), to: &state))
    }

    @Test func stonesAreNeitherMadeNorLost() {
        for width in TurretOptions.Width.allCases {
            var state = Rules.newGame(options: TurretOptions(width: width, stones: .varied), seed: 3)
            var placed = 0
            for _ in 0..<60 where !state.isOver {
                let size = state.stone.cells.count
                place(&state)
                if state.isOver { break }
                placed += size
                #expect(occupied(state) == placed - state.courses * state.width)
                #expect(linksAgree(state))
            }
        }
    }

    @Test func aCarefulBuilderClearsManyCourses() {
        var state = Rules.newGame(options: TurretOptions(), seed: 11)
        for _ in 0..<200 where !state.isOver { place(&state) }
        #expect(!state.isOver && state.courses >= 40 && state.level >= 7)
    }

    @Test func randomPlayIsDeterministicAndSurvivesSaving() throws {
        for seed in UInt64(1)...6 {
            try checkRealtime(
                Rules.self, seed: seed, ticks: 3_000,
                input: { state, random in
                    switch random.int(below: 40) {
                    case 0: .hold(random.int(below: 3) - 1)
                    case 1: .rotate(clockwise: random.chance(1, in: 2))
                    case 2: .lower(random.chance(1, in: 2))
                    case 3 where random.chance(1, in: 6): .drop
                    case 4: .aim(random.int(below: state.width))
                    default: nil
                    }
                },
                invariant: { state in
                    #expect(state.isOver || Rules.fits(state.stone, moved: 0, 0, in: state))
                    #expect(linksAgree(state))
                })
        }
    }
}
