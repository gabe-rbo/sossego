import SuiteCore

/// Despensa: o camundongo junta farelos entre as estantes, fugindo dos gatos.
public enum PantryRules: RealtimeRules {
    public static let rulesVersion = 2
    public static let defaultOptions = PantryOptions()

    public static let mouseSpeed = 12
    static let scaredSpeed = 6
    static let readyTicks = 90
    static let cheeseTicks = 600
    static let napEvery = 1_000
    static let napTicks = 150
    static let basketTicks = 180
    /// Quão perto, em partes de casa, um gato precisa chegar.
    static let touch = 84

    public static func newGame(options: PantryOptions, seed: UInt64) -> PantryState {
        var state = PantryState(
            difficulty: options.difficulty, mouse: Walker(cell: PantryMaze.all[0].start),
            random: SeededGenerator(seed: seed))
        stock(&state)
        return state
    }

    public static func status(of state: PantryState) -> GameStatus {
        state.isOver ? .finished(.lost) : .playing
    }

    /// Quanto um gato anda no próximo passo; zero no cesto ou cochilando.
    public static func speed(of cat: PantryCat, in state: PantryState) -> Int {
        guard cat.waiting == 0, cat.walker.isMoving else { return 0 }
        if cat.scared > 0 { return scaredSpeed }
        return cat.nap > 0 ? 0 : catSpeed(of: state)
    }

    static func catSpeed(of state: PantryState) -> Int {
        min(11, state.difficulty.catSpeed + (state.level - 1) / 3)
    }

    static func scaredTicks(of state: PantryState) -> Int { max(180, 420 - 30 * (state.level - 1)) }

    // MARK: Ações

    public static func apply(_ input: PantryInput, to state: inout PantryState) -> Bool {
        guard !state.isOver else { return false }
        switch input {
        case .turn(let direction):
            guard state.wanted != direction || state.goal != nil else { return false }
            state.wanted = direction
            state.goal = nil
            // Dar meia-volta vale na hora, no meio do caminho.
            if state.mouse.step > 0, direction == state.mouse.heading.opposite { reverse(&state.mouse) }
            return true
        case .go(let cell):
            guard state.maze.isFloor(cell), state.goal != cell else { return false }
            state.goal = cell
            state.wanted = nil
            if state.mouse.step > 0,
               state.maze.firstStep(from: state.mouse.cell, to: cell) == state.mouse.heading.opposite
                || cell == state.mouse.cell
            {
                reverse(&state.mouse)
            }
            return true
        }
    }

    private static func reverse(_ walker: inout Walker) {
        walker.cell = walker.cell.moved(walker.heading)
        walker.heading = walker.heading.opposite
        walker.step = Walker.unit - walker.step
    }

    // MARK: Passo

    public static func tick(_ state: inout PantryState) {
        guard !state.isOver else { return }
        if state.ready > 0 {
            state.ready -= 1
            return
        }
        if state.cheese > 0 { state.cheese -= 1 }
        moveMouse(&state)
        if meet(&state) { return }
        moveCats(&state)
        if meet(&state) { return }
        if state.crumbsLeft == 0 {
            state.score += 100 * state.level
            state.level += 1
            stock(&state)
        }
    }

    private static func moveMouse(_ state: inout PantryState) {
        let maze = state.maze
        // No meio de uma casa, o pedido novo vale já.
        if state.mouse.step == 0 { steer(&state) }
        guard state.mouse.isMoving else { return }
        state.mouse.step += mouseSpeed
        while state.mouse.step >= Walker.unit {
            state.mouse.step -= Walker.unit
            state.mouse.cell = state.mouse.cell.moved(state.mouse.heading)
            collect(&state)
            if let other = maze.holes[state.mouse.cell] {
                let entrance = state.mouse.cell
                state.mouse.cell = other
                if !maze.isFloor(other.moved(state.mouse.heading)) {
                    state.mouse.heading = maze.openDirections(from: other)[0]
                }
                // Clicar numa toca, em qualquer das bocas, é atravessá-la e parar na saída.
                if state.goal == other || state.goal == entrance {
                    state.goal = nil
                    state.mouse.isMoving = false
                    state.mouse.step = 0
                    return
                }
            }
            steer(&state)
            if !state.mouse.isMoving {
                state.mouse.step = 0
                return
            }
        }
    }

    /// No meio de uma casa, escolhe para onde seguir.
    private static func steer(_ state: inout PantryState) {
        let maze = state.maze
        if let goal = state.goal {
            guard let direction = maze.firstStep(from: state.mouse.cell, to: goal) else {
                state.goal = nil
                state.mouse.isMoving = false
                return
            }
            state.mouse.heading = direction
            state.mouse.isMoving = true
        } else if let wanted = state.wanted, maze.isFloor(state.mouse.cell.moved(wanted)) {
            state.mouse.heading = wanted
            state.mouse.isMoving = true
        } else if state.mouse.isMoving {
            state.mouse.isMoving = maze.isFloor(state.mouse.cell.moved(state.mouse.heading))
        }
    }

    private static func collect(_ state: inout PantryState) {
        let cell = state.mouse.cell
        let index = PantryMaze.size.index(cell)
        if state.crumbs[index] {
            state.crumbs[index] = false
            state.score += 10
            // O queijo aparece duas vezes por fase: com um terço e com dois terços dos farelos.
            let total = state.maze.crumbs.count { $0 }
            if state.cheeses < 2, total - state.crumbsLeft >= total * (state.cheeses + 1) / 3 {
                state.cheeses += 1
                state.cheese = cheeseTicks
            }
        }
        if state.cheese > 0, cell == state.maze.start {
            state.cheese = 0
            state.score += 100
        }
        if let bell = state.bells.firstIndex(of: cell) {
            state.bells.remove(at: bell)
            state.score += 50
            state.chain = 0
            let duration = scaredTicks(of: state)
            for number in state.cats.indices where state.cats[number].waiting == 0 {
                state.cats[number].scared = duration
                state.cats[number].nap = 0
                if state.cats[number].walker.step > 0 { reverse(&state.cats[number].walker) }
            }
        }
    }

    // MARK: Gatos

    private static func moveCats(_ state: inout PantryState) {
        let maze = state.maze
        var random = state.random
        defer { state.random = random }
        for number in state.cats.indices {
            var cat = state.cats[number]
            defer { state.cats[number] = cat }
            if cat.waiting > 0 {
                cat.waiting -= 1
                continue
            }
            if cat.scared > 0 {
                cat.scared -= 1
            } else if cat.nap > 0 {
                cat.nap -= 1
                continue
            } else {
                cat.awake += 1
                if cat.awake >= napEvery {
                    cat.awake = 0
                    cat.nap = napTicks
                    continue
                }
            }
            if !cat.walker.isMoving { turn(&cat, in: state, maze: maze, random: &random) }
            cat.walker.step += cat.scared > 0 ? scaredSpeed : catSpeed(of: state)
            while cat.walker.step >= Walker.unit {
                cat.walker.step -= Walker.unit
                cat.walker.cell = cat.walker.cell.moved(cat.walker.heading)
                turn(&cat, in: state, maze: maze, random: &random)
            }
        }
    }

    /// Escolhe o caminho num cruzamento, sem voltar para trás.
    private static func turn(
        _ cat: inout PantryCat, in state: PantryState, maze: PantryMaze, random: inout SeededGenerator
    ) {
        var open = maze.openDirections(from: cat.walker.cell)
        if cat.walker.isMoving, open.count > 1 { open.removeAll { $0 == cat.walker.heading.opposite } }
        cat.walker.isMoving = true
        guard open.count > 1 else {
            cat.walker.heading = open[0]
            return
        }
        let target = target(of: cat, in: state, maze: maze)
        if cat.scared > 0 {
            let away = maze.distances(to: state.mouse.cell)
            cat.walker.heading = open.max {
                away[PantryMaze.size.index(cat.walker.cell.moved($0))]
                    < away[PantryMaze.size.index(cat.walker.cell.moved($1))]
            }!
        } else if let target {
            let distance = maze.distances(to: target)
            cat.walker.heading = open.min {
                distance[PantryMaze.size.index(cat.walker.cell.moved($0))]
                    < distance[PantryMaze.size.index(cat.walker.cell.moved($1))]
            }!
        } else {
            cat.walker.heading = open[random.int(below: open.count)]
        }
    }

    /// Aonde este gato quer ir; `nil` quando passeia sem rumo.
    private static func target(of cat: PantryCat, in state: PantryState, maze: PantryMaze) -> GridPoint? {
        let mouse = state.mouse.cell
        switch cat.kind {
        case .mingau:
            return mouse
        case .fumaca:
            var ahead = mouse
            for _ in 0..<4 where maze.isFloor(ahead.moved(state.mouse.heading)) {
                ahead = ahead.moved(state.mouse.heading)
            }
            // De perto, vai direto: senão ficaria rodando em volta.
            let near = maze.distances(to: mouse)[PantryMaze.size.index(cat.walker.cell)] <= 3
            return near ? mouse : ahead
        case .canela:
            let distance = maze.distances(to: mouse)
            if distance[PantryMaze.size.index(cat.walker.cell)] <= 6 { return mouse }
            return state.bells.min {
                distance[PantryMaze.size.index($0)] < distance[PantryMaze.size.index($1)]
            } ?? mouse
        case .pingo:
            return maze.distances(to: mouse)[PantryMaze.size.index(cat.walker.cell)] <= 4 ? mouse : nil
        }
    }

    // MARK: Encontros

    /// Resolve os encontros com os gatos. Devolve `true` se o camundongo foi pego.
    private static func meet(_ state: inout PantryState) -> Bool {
        let mouse = state.mouse.position
        for number in state.cats.indices where state.cats[number].waiting == 0 {
            let cat = state.cats[number].walker.position
            guard abs(cat.x - mouse.x) + abs(cat.y - mouse.y) < touch else { continue }
            if state.cats[number].scared > 0 {
                state.score += 30 << min(state.chain, 3)
                state.chain += 1
                state.cats[number].scared = 0
                state.cats[number].waiting = basketTicks
                state.cats[number].walker = Walker(cell: state.maze.basket)
            } else {
                state.lives -= 1
                if state.lives <= 0 {
                    state.isOver = true
                } else {
                    reset(&state)
                }
                return true
            }
        }
        return false
    }

    /// Todos de volta ao começo; os farelos ficam como estão.
    private static func reset(_ state: inout PantryState) {
        state.mouse = Walker(cell: state.maze.start)
        state.wanted = nil
        state.goal = nil
        state.ready = readyTicks
        state.cats = PantryCat.Kind.allCases.prefix(state.difficulty.cats).enumerated().map { number, kind in
            PantryCat(kind: kind, walker: Walker(cell: state.maze.basket), waiting: 30 + 180 * number)
        }
    }

    private static func stock(_ state: inout PantryState) {
        state.crumbs = state.maze.crumbs
        state.bells = state.maze.bells
        state.cheese = 0
        state.cheeses = 0
        reset(&state)
    }
}
