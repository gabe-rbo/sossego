import SuiteCore

/// Bombas num labirinto: estourar caixotes, pegar reforços e ser o último tatu de pé.
///
/// As posições são inteiras, `unit` por casa, para a partida dar o mesmo resultado em qualquer Mac. Um tatu está
/// sempre centrado numa linha ou numa coluna.
public enum BlastRules: RealtimeRules {
    public typealias Options = BlastOptions
    public typealias State = BlastState
    public typealias Input = BlastInput

    public static let rulesVersion = 1
    public static let defaultOptions = BlastOptions()

    public static let size = GridSize(rows: 11, columns: 13)
    public static let unit = 240
    /// Passos até uma bomba estourar.
    public static let fuse = 150
    public static let flameTicks = 30
    public static let readyTicks = 100
    public static let endingTicks = 120
    public static let shellTicks = 90
    public static let digTicks = 30
    public static let slideSpeed = 24
    /// Passos entre um anel alagado e o seguinte, e de aviso antes de cada um.
    public static let ringTicks = 300
    public static let warningTicks = 120
    /// De cada cem caixotes, quantos deixam um reforço.
    static let itemPercent = 40

    // MARK: Casas

    public static func center(_ cell: Int) -> (x: Int, y: Int) {
        (cell % size.columns * unit + unit / 2, cell / size.columns * unit + unit / 2)
    }

    public static func cell(x: Int, y: Int) -> Int { y / unit * size.columns + x / unit }

    /// A casa vizinha, se existir.
    public static func neighbor(of cell: Int, _ direction: GridDirection) -> Int? {
        let row = cell / size.columns + direction.rowDelta, column = cell % size.columns + direction.columnDelta
        guard row >= 0, row < size.rows, column >= 0, column < size.columns else { return nil }
        return row * size.columns + column
    }

    /// De 0, a beira, a 5, o meio. A chuva alaga de fora para dentro.
    public static func ring(of cell: Int) -> Int {
        let row = cell / size.columns, column = cell % size.columns
        return min(row, size.rows - 1 - row, column, size.columns - 1 - column)
    }

    /// Em que passo da rodada a casa alaga. As três do meio alagam uma de cada vez, a do centro por último: juntas,
    /// quem sobrasse ali caía no mesmo passo e a rodada empatava.
    public static func floodTick(of cell: Int, options: BlastOptions) -> Int {
        let ring = ring(of: cell)
        var tick = options.seconds * 60 + ring * ringTicks
        if ring == 5 {
            let column = cell % size.columns, middle = size.columns / 2
            tick += column < middle ? 0 : column > middle ? ringTicks / 2 : ringTicks
        }
        return tick
    }

    /// As casas que o estouro de uma bomba alcança. Rocha barra antes; caixote e outra bomba barram depois de pegos.
    public static func blast(
        from origin: Int, range: Int, tiles: [BlastTile], hasBomb: (Int) -> Bool
    ) -> [Int] {
        var cells = [origin]
        for direction in GridDirection.allCases {
            var cell = origin
            for _ in 0..<range {
                guard let next = neighbor(of: cell, direction), tiles[next] != .rock, tiles[next] != .water
                else { break }
                cell = next
                cells.append(cell)
                if tiles[cell] == .crate || hasBomb(cell) { break }
            }
        }
        return cells
    }

    // MARK: Começo

    public static func newGame(options: BlastOptions, seed: UInt64) -> BlastState {
        let options = options.normalized
        var random = SeededGenerator(seed: seed)
        let arena = options.arena ?? random.element(of: BlastOptions.Arena.allCases)!
        let tiles = BlastArena.tiles(arena, random: &random)
        let memories = (0..<options.seats).map { _ in BlastMemory(seed: random.next()) }
        return BlastState(
            options: options, random: random, arena: arena, tiles: tiles,
            items: Array(repeating: nil, count: size.count),
            tatus: (0..<options.seats).map { BlastTatu(cell: BlastArena.spawns[$0]) },
            flames: Array(repeating: 0, count: size.count), wins: Array(repeating: 0, count: options.seats),
            memories: memories)
    }

    private static func startRound(_ state: inout BlastState) {
        state.round += 1
        if state.options.arena == nil {
            // Nunca a mesma pedreira duas vezes seguidas.
            let others = BlastOptions.Arena.allCases.filter { $0 != state.arena }
            state.arena = state.random.element(of: others)!
        }
        state.tiles = BlastArena.tiles(state.arena, random: &state.random)
        state.items = Array(repeating: nil, count: size.count)
        state.bombs = []
        state.flames = Array(repeating: 0, count: size.count)
        // Quem segurava uma tecla continua segurando.
        state.tatus = state.tatus.indices.map { seat in
            var tatu = BlastTatu(cell: BlastArena.spawns[seat])
            if state.isPerson(seat) { tatu.holding = state.tatus[seat].holding }
            return tatu
        }
        state.memories = (0..<state.options.seats).map { _ in BlastMemory(seed: state.random.next()) }
        state.phase = .ready
        state.wait = readyTicks
        state.clock = 0
    }

    public static func status(of state: BlastState) -> GameStatus {
        guard state.phase == .over else { return .playing }
        return .finished(state.champion.map { .won(by: [Seat($0)]) } ?? .draw)
    }

    // MARK: Ações

    public static func apply(_ input: BlastInput, to state: inout BlastState) -> Bool {
        switch input {
        case .hold(let player, let direction):
            guard canAct(player, in: state) else { return false }
            guard state.tatus[player].holding != direction || state.tatus[player].goal != nil else { return false }
            state.tatus[player].holding = direction
            state.tatus[player].goal = nil
            return true
        case .drop(let player):
            guard canAct(player, in: state), state.phase != .ready else { return false }
            return drop(player, in: &state)
        case .go(let player, let cell):
            guard canAct(player, in: state), cell >= 0, cell < size.count else { return false }
            state.tatus[player].holding = nil
            state.tatus[player].goal = cell
            return true
        }
    }

    private static func canAct(_ player: Int, in state: BlastState) -> Bool {
        player >= 0 && player < state.options.people && state.tatus[player].isAlive && state.phase != .over
    }

    public static func canDrop(_ seat: Int, in state: BlastState) -> Bool {
        let tatu = state.tatus[seat], cell = tatu.cell
        return tatu.isAlive && state.tiles[cell] == .floor
            && state.bombs.count { $0.owner == seat } < tatu.capacity
            && !state.bombs.contains { $0.cell == cell }
    }

    private static func drop(_ seat: Int, in state: inout BlastState) -> Bool {
        guard canDrop(seat, in: state) else { return false }
        state.bombs.append(BlastBomb(owner: seat, cell: state.tatus[seat].cell, range: state.tatus[seat].range))
        return true
    }

    // MARK: Passo

    public static func tick(_ state: inout BlastState) {
        switch state.phase {
        case .over: return
        case .ready:
            state.wait -= 1
            if state.wait <= 0 { state.phase = .playing }
            return
        case .playing, .ending:
            break
        }
        state.clock += 1
        for cell in state.flames.indices where state.flames[cell] > 0 { state.flames[cell] -= 1 }
        flood(&state)
        think(&state)
        move(&state)
        slide(&state)
        explode(&state)
        hurt(&state)
        collect(&state)
        finish(&state)
    }

    private static func flood(_ state: inout BlastState) {
        guard state.clock >= state.options.seconds * 60 else { return }
        for cell in 0..<size.count
        where state.tiles[cell] != .water && floodTick(of: cell, options: state.options) <= state.clock {
            state.tiles[cell] = .water
            state.items[cell] = nil
            state.flames[cell] = 0
        }
        state.bombs.removeAll { state.tiles[$0.cell] == .water }
    }

    /// Todos os computadores decidem olhando a mesma posição; só depois as decisões valem.
    private static func think(_ state: inout BlastState) {
        let computers = (state.options.people..<state.options.seats).filter { state.tatus[$0].isAlive }
        guard !computers.isEmpty else { return }
        let sight = BlastSight(state)
        var orders: [(seat: Int, order: BlastOrder)] = []
        for seat in computers {
            orders.append((seat, BlastBrain.decide(
                sight, me: seat, level: state.options.level, memory: &state.memories[seat])))
        }
        // A vez de soltar primeiro roda, para nenhum lugar levar sempre a melhor.
        for offset in orders.indices {
            let (seat, order) = orders[(offset + state.clock) % orders.count]
            state.tatus[seat].holding = order.direction
            if order.drop { _ = drop(seat, in: &state) }
        }
    }

    /// Dá para entrar na casa: sem rocha, caixote nem bomba.
    static func isOpen(_ cell: Int?, in state: BlastState) -> Bool {
        guard let cell else { return false }
        return (state.tiles[cell] == .floor || state.tiles[cell] == .water)
            && !state.bombs.contains { $0.cell == cell }
    }

    private static func move(_ state: inout BlastState) {
        var kicks: [(bomb: Int, direction: GridDirection)] = []
        var dug: [(cell: Int, seat: Int)] = []
        for seat in state.tatus.indices where state.tatus[seat].isAlive {
            var tatu = state.tatus[seat]
            var direction = tatu.holding
            if direction == nil, let goal = tatu.goal { direction = step(toward: goal, &tatu, in: state) }
            guard let direction else {
                tatu.digging = 0
                state.tatus[seat] = tatu
                continue
            }
            tatu.facing = direction
            let pushed = walk(&tatu, direction, in: state)
            var isDigging = false
            if let pushed {
                if let bomb = state.bombs.firstIndex(where: { $0.cell == pushed }) {
                    if tatu.kick, state.bombs[bomb].slide == nil { kicks.append((bomb, direction)) }
                } else if state.tiles[pushed] == .crate, tatu.claws > 0 {
                    isDigging = true
                    tatu.digging += 1
                    if tatu.digging >= digTicks {
                        dug.append((pushed, seat))
                        tatu.digging = 0
                    }
                }
            }
            if !isDigging { tatu.digging = 0 }
            state.tatus[seat] = tatu
        }
        // Dois coices na mesma bomba no mesmo passo se anulam.
        for kick in kicks where kicks.count(where: { $0.bomb == kick.bomb }) == 1 {
            state.bombs[kick.bomb].slide = kick.direction
        }
        for (cell, seat) in dug {
            state.tatus[seat].claws -= 1
            guard state.tiles[cell] == .crate else { continue }
            state.tiles[cell] = .floor
            state.items[cell] = rollItem(&state)
        }
    }

    /// Anda um passo. Devolve a casa contra a qual o tatu está encostado, se estiver.
    private static func walk(_ tatu: inout BlastTatu, _ direction: GridDirection, in state: BlastState) -> Int? {
        let isHorizontal = direction.columnDelta != 0
        let sign = direction.columnDelta + direction.rowDelta
        /// A coordenada no sentido do movimento e a atravessada.
        var along = isHorizontal ? tatu.x : tatu.y
        var across = isHorizontal ? tatu.y : tatu.x
        let cell = tatu.cell
        let lane = across / unit * unit + unit / 2
        if across != lane {
            // Entre duas faixas: vai para a que deixa seguir, para a curva não exigir pontaria.
            let side: GridDirection = isHorizontal ? (across > lane ? .down : .up) : (across > lane ? .right : .left)
            let beside = neighbor(of: cell, side).flatMap { isOpen($0, in: state) ? $0 : nil }
            let nextLane = lane + (across > lane ? unit : -unit)
            /// Há na frente da casa algo que este tatu pode cavar ou empurrar.
            func isWorkable(_ from: Int?) -> Bool {
                guard let from, let ahead = neighbor(of: from, direction) else { return false }
                if state.bombs.contains(where: { $0.cell == ahead }) { return tatu.kick }
                return state.tiles[ahead] == .crate && tatu.claws > 0
            }
            var target = lane
            if !isOpen(neighbor(of: cell, direction), in: state) {
                if let beside, isOpen(neighbor(of: beside, direction), in: state) {
                    target = nextLane
                } else if !isWorkable(cell), isWorkable(beside) {
                    target = nextLane
                }
            }
            across += max(-tatu.speed, min(tatu.speed, target - across))
            if isHorizontal { tatu.y = across } else { tatu.x = across }
            return nil
        }
        let middle = along / unit * unit + unit / 2
        var next = along + sign * tatu.speed
        var pushed: Int?
        if let ahead = neighbor(of: cell, direction) {
            if !isOpen(ahead, in: state) {
                next = sign > 0 ? min(next, max(along, middle)) : max(next, min(along, middle))
                if next == middle, along == middle { pushed = ahead }
            }
        } else {
            next = sign > 0 ? min(next, max(along, middle)) : max(next, min(along, middle))
        }
        along = next
        if isHorizontal { tatu.x = along } else { tatu.y = along }
        return pushed
    }

    /// A direção do próximo passo até a casa clicada, ou até onde der para chegar perto dela.
    private static func step(toward goal: Int, _ tatu: inout BlastTatu, in state: BlastState) -> GridDirection? {
        let start = tatu.cell
        var first = [GridDirection?](repeating: nil, count: size.count)
        var seen = [Bool](repeating: false, count: size.count)
        seen[start] = true
        var queue = [start], head = 0
        var best = start
        func distance(_ cell: Int) -> Int {
            abs(cell / size.columns - goal / size.columns) + abs(cell % size.columns - goal % size.columns)
        }
        while head < queue.count, best != goal {
            let cell = queue[head]
            head += 1
            for direction in GridDirection.allCases {
                guard let next = neighbor(of: cell, direction), !seen[next], isOpen(next, in: state),
                      state.tiles[next] != .water else { continue }
                seen[next] = true
                first[next] = first[cell] ?? direction
                queue.append(next)
                if distance(next) < distance(best) { best = next }
            }
        }
        if let direction = first[best] { return direction }
        // Já na casa: acaba de chegar ao meio dela.
        let middle = center(start)
        tatu.x += max(-tatu.speed, min(tatu.speed, middle.x - tatu.x))
        tatu.y += max(-tatu.speed, min(tatu.speed, middle.y - tatu.y))
        if tatu.x == middle.x, tatu.y == middle.y { tatu.goal = nil }
        return nil
    }

    private static func slide(_ state: inout BlastState) {
        for index in state.bombs.indices {
            guard let direction = state.bombs[index].slide else { continue }
            var bomb = state.bombs[index]
            let cell = bomb.cell
            let ahead = neighbor(of: cell, direction)
            let isBlocked = ahead.map { next in
                state.tiles[next] == .rock || state.tiles[next] == .crate
                    || state.bombs.contains { $0.cell == next }
                    || state.tatus.contains { $0.isAlive && $0.cell == next }
            } ?? true
            bomb.x += direction.columnDelta * slideSpeed
            bomb.y += direction.rowDelta * slideSpeed
            if isBlocked {
                let middle = center(cell)
                let passed = (bomb.x - middle.x) * direction.columnDelta + (bomb.y - middle.y) * direction.rowDelta
                if passed >= 0 {
                    (bomb.x, bomb.y) = middle
                    bomb.slide = nil
                }
            }
            state.bombs[index] = bomb
        }
    }

    /// As bombas que estouram neste passo, com todas as que elas acendem. Os caixotes só caem depois de todo o
    /// fogo calculado, para a ordem das bombas não mudar nada.
    private static func explode(_ state: inout BlastState) {
        for index in state.bombs.indices { state.bombs[index].timer -= 1 }
        var queue = state.bombs.indices.filter {
            state.bombs[$0].timer <= 0 || state.flames[state.bombs[$0].cell] > 0
        }
        guard !queue.isEmpty else { return }
        var bombAt = [Int?](repeating: nil, count: size.count)
        for (index, bomb) in state.bombs.enumerated() { bombAt[bomb.cell] = index }
        var exploded = [Bool](repeating: false, count: state.bombs.count)
        var fire = [Bool](repeating: false, count: size.count)
        while let index = queue.popLast() {
            guard !exploded[index] else { continue }
            exploded[index] = true
            let bomb = state.bombs[index]
            for cell in blast(from: bomb.cell, range: bomb.range, tiles: state.tiles, hasBomb: { bombAt[$0] != nil }) {
                fire[cell] = true
                if let other = bombAt[cell], !exploded[other] { queue.append(other) }
            }
        }
        state.bombs = state.bombs.indices.filter { !exploded[$0] }.map { state.bombs[$0] }
        for cell in 0..<size.count where fire[cell] {
            state.flames[cell] = UInt8(flameTicks)
            state.items[cell] = nil
            if state.tiles[cell] == .crate {
                state.tiles[cell] = .floor
                state.items[cell] = rollItem(&state)
            }
        }
    }

    /// Sorteado só quando o caixote cai: não há nada escondido para o computador espiar.
    private static func rollItem(_ state: inout BlastState) -> BlastItem? {
        guard state.random.int(below: 100) < itemPercent else { return nil }
        let weights: [(BlastItem, Int)] = [
            (.powder, 30), (.satchel, 30), (.sandals, 16),
            (.kick, state.options.kick ? 10 : 0), (.shell, state.options.shell ? 6 : 0),
            (.claw, state.options.dig ? 8 : 0),
        ]
        var roll = state.random.int(below: weights.reduce(0) { $0 + $1.1 })
        for (item, weight) in weights {
            if roll < weight { return item }
            roll -= weight
        }
        return nil
    }

    private static func hurt(_ state: inout BlastState) {
        for seat in state.tatus.indices {
            guard state.tatus[seat].isAlive else {
                state.tatus[seat].fallen += 1
                continue
            }
            if state.tatus[seat].invulnerable > 0 { state.tatus[seat].invulnerable -= 1 }
            let cell = state.tatus[seat].cell
            if state.tiles[cell] == .water {
                fall(seat, in: &state)
            } else if state.flames[cell] > 0, state.tatus[seat].invulnerable == 0 {
                if state.tatus[seat].shell {
                    state.tatus[seat].shell = false
                    state.tatus[seat].invulnerable = shellTicks
                } else {
                    fall(seat, in: &state)
                }
            }
        }
    }

    private static func fall(_ seat: Int, in state: inout BlastState) {
        state.tatus[seat].isAlive = false
        state.tatus[seat].holding = nil
        state.tatus[seat].goal = nil
        state.tatus[seat].digging = 0
    }

    /// Cada reforço vai para quem está mais perto do meio da casa; no empate, fica onde está.
    private static func collect(_ state: inout BlastState) {
        for cell in 0..<size.count {
            guard let item = state.items[cell] else { continue }
            let middle = center(cell)
            var best: [Int] = [], shortest = Int.max
            for (seat, tatu) in state.tatus.enumerated() where tatu.isAlive && tatu.cell == cell {
                let distance = abs(tatu.x - middle.x) + abs(tatu.y - middle.y)
                if distance < shortest { (best, shortest) = ([seat], distance) }
                else if distance == shortest { best.append(seat) }
            }
            guard best.count == 1, let seat = best.first else { continue }
            state.items[cell] = nil
            give(item, to: &state.tatus[seat])
        }
    }

    static func give(_ item: BlastItem, to tatu: inout BlastTatu) {
        switch item {
        case .powder: tatu.range = min(tatu.range + 1, 7)
        case .satchel: tatu.capacity = min(tatu.capacity + 1, 6)
        case .sandals: tatu.sandals = min(tatu.sandals + 1, 3)
        case .kick: tatu.kick = true
        case .shell: tatu.shell = true
        case .claw: tatu.claws = min(tatu.claws + 2, 6)
        }
    }

    private static func finish(_ state: inout BlastState) {
        if state.phase == .playing {
            if state.alive.count <= 1 {
                state.phase = .ending
                state.wait = endingTicks
            }
            return
        }
        state.wait -= 1
        guard state.wait <= 0 else { return }
        let alive = state.alive
        state.roundWinner = alive.count == 1 ? alive[0] : nil
        if let winner = state.roundWinner { state.wins[winner] += 1 }
        let most = state.wins.max() ?? 0
        // Com muitos empates, a partida não fica sem fim: ganha quem venceu mais rodadas.
        let isLast = state.round >= state.options.wins * state.options.seats + 2
        if most >= state.options.wins || isLast {
            let leaders = state.wins.indices.filter { state.wins[$0] == most }
            state.champion = leaders.count == 1 ? leaders[0] : nil
            state.phase = .over
        } else {
            startRound(&state)
        }
    }
}
