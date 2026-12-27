import ArcadeKit
import PantryRules
import SuiteCore
import Testing

private typealias Rules = PantryRules

private let size = PantryMaze.size

/// Uma partida já andando, sem gatos, a não ser os que o teste puser.
private func quiet(_ cats: [PantryCat] = []) -> PantryState {
    var state = Rules.newGame(options: PantryOptions(), seed: 1)
    state.ready = 0
    state.cats = cats
    return state
}

private func run(_ state: inout PantryState, _ ticks: Int) {
    for _ in 0..<ticks { Rules.tick(&state) }
}

private func cat(_ cell: GridPoint, waiting: Int = 0, scared: Int = 0, kind: PantryCat.Kind = .mingau) -> PantryCat {
    PantryCat(kind: kind, walker: Walker(cell: cell), waiting: waiting, scared: scared)
}

/// Um jogador que busca o farelo mais perto, contornando as casas perto de gatos despertos.
private func nextGoal(_ state: PantryState) -> GridDirection? {
    let maze = state.maze
    var danger = Set<GridPoint>()
    for other in state.cats where other.waiting == 0 && other.scared == 0 {
        var frontier = [other.walker.cell, other.walker.cell.moved(other.walker.heading)]
        for _ in 0..<3 {
            danger.formUnion(frontier)
            frontier = frontier.flatMap { point in maze.openDirections(from: point).map { point.moved($0) } }
        }
    }
    func search(avoiding: Set<GridPoint>) -> GridDirection? {
        var seen: Set = [state.mouse.cell]
        var queue: [(GridPoint, GridDirection?)] = [(state.mouse.cell, nil)]
        var next = 0
        while next < queue.count {
            let (point, first) = queue[next]
            next += 1
            for direction in maze.openDirections(from: point) {
                var other = point.moved(direction)
                other = maze.holes[other] ?? other
                guard !avoiding.contains(other), seen.insert(other).inserted else { continue }
                if state.crumbs[size.index(other)] { return first ?? direction }
                queue.append((other, first ?? direction))
            }
        }
        return nil
    }
    return search(avoiding: danger) ?? search(avoiding: [])
}

@Suite struct PantryTests {
    @Test func everyMazeHasNoDeadEndsAndIsAllReachable() {
        for maze in PantryMaze.all {
            let floor = size.points.filter(maze.isFloor)
            #expect(floor.allSatisfy { maze.openDirections(from: $0).count >= 2 })
            #expect(maze.holes.count == 4 && maze.bells.count == 4)
            #expect(maze.isFloor(maze.start) && maze.isFloor(maze.basket))
            // Os gatos, que não usam as tocas, chegam a todo lugar.
            var seen: Set = [maze.basket]
            var queue = [maze.basket]
            while let point = queue.popLast() {
                for other in maze.openDirections(from: point).map({ point.moved($0) }) where seen.insert(other).inserted {
                    queue.append(other)
                }
            }
            #expect(seen.count == floor.count)
            #expect(size.points.filter { !maze.isFloor($0) && ($0.row == 0 || $0.column == 0) }.count >= 31)
        }
    }

    @Test func seedIsStableForever() {
        var state = Rules.newGame(options: PantryOptions(), seed: 7)
        state.ready = 0
        // O Pingo é quem sorteia o caminho.
        state.cats = [cat(state.maze.basket, kind: .pingo)]
        var path: [GridPoint] = []
        for _ in 0..<6 {
            run(&state, 100)
            path.append(state.cats[0].walker.cell)
        }
        #expect(path == [GridPoint(3, 14), GridPoint(8, 17), GridPoint(7, 13), GridPoint(3, 17), GridPoint(9, 16),
                         GridPoint(11, 10)])
    }

    @Test func nothingMovesWhileGettingReady() {
        var state = Rules.newGame(options: PantryOptions(), seed: 1)
        let start = state.mouse
        _ = Rules.apply(.turn(.left), to: &state)
        run(&state, 90)
        #expect(state.mouse == start)
        run(&state, 10)
        #expect(state.mouse.cell.column == start.cell.column - 1 && state.score == 10)
    }

    @Test func aTurnIsKeptUntilItFits() {
        var state = quiet()
        _ = Rules.apply(.turn(.left), to: &state)
        // Na largada há parede abaixo: o pedido fica guardado e nada anda.
        _ = Rules.apply(.turn(.down), to: &state)
        run(&state, 1)
        #expect(!state.mouse.isMoving)
        _ = Rules.apply(.turn(.left), to: &state)
        run(&state, 15)
        _ = Rules.apply(.turn(.up), to: &state)
        run(&state, 200)
        #expect(state.mouse.cell.row < state.maze.start.row)
    }

    @Test func turningBackWorksHalfwayThrough() {
        var state = quiet()
        _ = Rules.apply(.turn(.left), to: &state)
        run(&state, 5)
        let before = state.mouse.position
        _ = Rules.apply(.turn(.right), to: &state)
        #expect(state.mouse.position == before)
        run(&state, 1)
        #expect(state.mouse.position.x > before.x)
    }

    @Test func holesTakeTheMouseAcross() {
        var state = quiet()
        state.mouse = Walker(cell: GridPoint(2, 1), heading: .up)
        _ = Rules.apply(.turn(.up), to: &state)
        run(&state, 10)
        #expect(state.mouse.cell == GridPoint(11, 17))
    }

    @Test func clickingAHoleGoesThroughAndStops() {
        for mouth in [GridPoint(1, 1), GridPoint(11, 17)] {
            var state = quiet()
            state.mouse = Walker(cell: GridPoint(3, 1), heading: .up)
            #expect(Rules.apply(.go(mouth), to: &state))
            run(&state, 600)
            #expect(!state.mouse.isMoving && state.goal == nil)
            #expect(state.mouse.cell == GridPoint(11, 17) || state.mouse.cell == GridPoint(1, 1))
        }
    }

    @Test func clickingWalksThereOnItsOwn() {
        var state = quiet()
        #expect(!Rules.apply(.go(GridPoint(0, 0)), to: &state))
        #expect(Rules.apply(.go(GridPoint(3, 7)), to: &state))
        run(&state, 400)
        #expect(state.mouse.cell == GridPoint(3, 7) && !state.mouse.isMoving)
    }

    @Test func theBellScaresCatsAndTheMouseSendsThemHome() {
        var state = quiet([cat(GridPoint(11, 3)), cat(GridPoint(1, 9), waiting: 500)])
        let bell = state.bells[0]
        state.mouse = Walker(cell: GridPoint(bell.row, bell.column + 1))
        _ = Rules.apply(.turn(.left), to: &state)
        run(&state, 10)
        #expect(state.bells.count == 3 && state.cats[0].scared > 0 && state.cats[1].scared == 0)
        state.cats[0].walker = Walker(cell: state.mouse.cell)
        let score = state.score
        run(&state, 1)
        #expect(state.lives == 3 && state.score >= score + 30 && state.cats[0].waiting > 0)
    }

    @Test func aCatCostsALifeAndTheLastOneEndsIt() {
        var state = quiet()
        for life in [3, 2, 1] {
            #expect(state.lives == life)
            state.ready = 0
            state.cats = [cat(state.maze.start)]
            run(&state, 1)
        }
        #expect(state.isOver && Rules.status(of: state) == .finished(.lost))
        #expect(!Rules.apply(.turn(.left), to: &state))
    }

    @Test func pickingTheLastCrumbStocksTheNextPantry() {
        var state = quiet()
        let beside = GridPoint(state.maze.start.row, state.maze.start.column - 1)
        state.crumbs = state.crumbs.indices.map { $0 == size.index(beside) }
        _ = Rules.apply(.turn(.left), to: &state)
        run(&state, 10)
        #expect(state.level == 2 && state.crumbsLeft == state.maze.crumbs.count { $0 } && state.ready > 0)
    }

    @Test func aCarefulMouseClearsThePantry() {
        var state = Rules.newGame(options: PantryOptions(difficulty: .easy), seed: 2)
        var last: GridPoint?
        for _ in 0..<40_000 where state.level == 1 && !state.isOver {
            if state.mouse.step == 0 || state.mouse.cell != last {
                last = state.mouse.cell
                if let direction = nextGoal(state) { _ = Rules.apply(.turn(direction), to: &state) }
            }
            Rules.tick(&state)
        }
        #expect(state.level == 2, "farelos \(state.crumbsLeft), vidas \(state.lives), pontos \(state.score)")
    }

    @Test func randomPlayIsDeterministicAndSurvivesSaving() throws {
        for seed in UInt64(1)...6 {
            try checkRealtime(
                Rules.self, options: PantryOptions(difficulty: .hard), seed: seed, ticks: 4_000,
                input: { state, random in
                    switch random.int(below: 30) {
                    case 0: .turn(random.element(of: GridDirection.allCases)!)
                    case 1 where random.chance(1, in: 4): .go(size.point(random.int(below: size.count)))
                    default: nil
                    }
                },
                invariant: { state in
                    #expect(state.maze.isFloor(state.mouse.cell))
                    #expect(state.mouse.step == 0 || state.maze.isFloor(state.mouse.cell.moved(state.mouse.heading)))
                    for other in state.cats {
                        #expect(state.maze.isFloor(other.walker.cell))
                        #expect(other.walker.step == 0
                            || state.maze.isFloor(other.walker.cell.moved(other.walker.heading)))
                    }
                })
        }
    }
}
