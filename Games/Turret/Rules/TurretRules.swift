import SuiteCore

/// Torreão: pedras descem numa torre redonda, que dá a volta. Uma fiada completa sai.
public enum TurretRules: RealtimeRules {
    public static let rulesVersion = 2
    public static let defaultOptions = TurretOptions()

    /// Passos apoiada antes de assentar, e quantas vezes um movimento pode recomeçar a contagem.
    public static let lockTicks = 36
    public static let lockResetLimit = 8
    /// Ao segurar um lado: espera antes de repetir e intervalo entre repetições.
    static let repeatDelay = 12
    static let repeatEvery = 4
    static let loweringTicks = 3

    /// Pontos por 1 a 5 fiadas de uma vez, multiplicados pelo nível.
    public static let points = [0, 10, 25, 45, 70, 100]

    public static func newGame(options: TurretOptions, seed: UInt64) -> TurretState {
        var random = SeededGenerator(seed: seed)
        let width = options.width.columns
        let stone = spawn(shapes: options.stones.shapes, width: width, random: &random)
        var state = TurretState(
            width: width, pace: options.pace, stones: options.stones,
            cells: Array(repeating: nil, count: width * TurretState.height), stone: stone, random: random)
        state.deepest = stone.y + stone.height
        return state
    }

    public static func status(of state: TurretState) -> GameStatus {
        state.isOver ? .finished(.lost) : .playing
    }

    /// Passos por fiada no nível atual: cada nível é um décimo mais rápido.
    public static func fallTicks(of state: TurretState) -> Int {
        var ticks = state.pace.fallTicks
        for _ in 1..<state.level where ticks > 6 { ticks = ticks * 9 / 10 }
        return max(6, ticks)
    }

    // MARK: Ações

    public static func apply(_ input: TurretInput, to state: inout TurretState) -> Bool {
        guard !state.isOver else { return false }
        switch input {
        case .hold(let direction):
            let direction = direction.signum()
            guard direction != state.held else { return false }
            state.held = direction
            state.heldTicks = 0
            if direction != 0 { state.aimed = nil }
            // O toque anda já, sem esperar o próximo passo.
            if direction != 0 { shift(&state, by: direction) }
            return true
        case .rotate(let clockwise):
            return rotate(&state, clockwise: clockwise)
        case .lower(let isLowering):
            guard isLowering != state.isLowering else { return false }
            state.isLowering = isLowering
            if isLowering { state.fallTimer = fallTicks(of: state) }
            return true
        case .drop:
            state.stone.y = landingRow(of: state)
            settle(&state)
            return true
        case .aim(let column):
            let isNew = state.aimed != column
            state.aimed = column
            return aim(&state, at: column) || isNew
        }
    }

    public static func tick(_ state: inout TurretState) {
        guard !state.isOver else { return }
        if state.held != 0 {
            state.heldTicks += 1
            let extra = state.heldTicks - repeatDelay
            if extra >= 0, extra % repeatEvery == 0 { shift(&state, by: state.held) }
        }
        let isResting = !fits(state.stone, moved: 0, 1, in: state)
        if isResting {
            state.fallTimer = 0
        } else {
            state.fallTimer += 1
            let interval = state.isLowering ? min(loweringTicks, fallTicks(of: state)) : fallTicks(of: state)
            if state.fallTimer >= interval {
                state.fallTimer = 0
                state.stone.y += 1
                if state.stone.y + state.stone.height > state.deepest {
                    state.deepest = state.stone.y + state.stone.height
                    state.lockTimer = 0
                    state.lockResets = 0
                    return
                }
            }
        }
        // Depois de tocar, o prazo corre mesmo que um giro a deixe no ar: senão girar a seguraria para sempre.
        if isResting || state.lockTimer > 0 {
            state.lockTimer += 1
            if state.lockTimer >= lockTicks {
                state.stone.y = landingRow(of: state)
                settle(&state)
            }
        }
    }

    // MARK: Movimento

    /// Se a pedra cabe deslocada. Acima da torre pode; abaixo dela ou sobre outra, não.
    public static func fits(_ stone: TurretStone, moved dx: Int, _ dy: Int, in state: TurretState) -> Bool {
        stone.cells.allSatisfy { offset in
            let row = stone.y + offset.y + dy
            if row >= TurretState.height { return false }
            return row < 0 || state.cell(column: state.wrapped(stone.x + offset.x + dx), row: row) == nil
        }
    }

    /// A fiada em que a pedra pararia se caísse agora.
    public static func landingRow(of state: TurretState) -> Int {
        var drop = 0
        while fits(state.stone, moved: 0, drop + 1, in: state) { drop += 1 }
        return state.stone.y + drop
    }

    @discardableResult
    private static func shift(_ state: inout TurretState, by dx: Int) -> Bool {
        guard fits(state.stone, moved: dx, 0, in: state) else { return false }
        state.stone.x = state.wrapped(state.stone.x + dx)
        postpone(&state)
        return true
    }

    private static func aim(_ state: inout TurretState, at column: Int) -> Bool {
        // A coluna apontada fica no meio da pedra; vai-se pelo caminho mais curto ao redor da torre.
        let target = state.wrapped(column - (state.stone.width - 1) / 2)
        var distance = state.wrapped(target - state.stone.x)
        if distance > state.width / 2 { distance -= state.width }
        var moved = false
        for _ in 0..<abs(distance) {
            guard shift(&state, by: distance.signum()) else { break }
            moved = true
        }
        return moved
    }

    private static func rotate(_ state: inout TurretState, clockwise: Bool) -> Bool {
        let old = state.stone
        var turned = old
        turned.cells = old.cells.map { offset in
            clockwise
                ? TurretOffset(old.height - 1 - offset.y, offset.x)
                : TurretOffset(offset.y, old.width - 1 - offset.x)
        }
        // Gira em torno do meio, para a pedra não passear.
        turned.x = state.wrapped(old.x + (old.width - turned.width) / 2)
        turned.y = old.y + (old.height - turned.height) / 2
        // Se não couber ali, tenta um passo ao lado ou uma fiada acima.
        for (dx, dy) in [(0, 0), (1, 0), (-1, 0), (0, -1), (2, 0), (-2, 0)]
        where fits(turned, moved: dx, dy, in: state) {
            turned.x = state.wrapped(turned.x + dx)
            turned.y += dy
            state.stone = turned
            postpone(&state)
            return true
        }
        return false
    }

    /// Mexer na pedra apoiada dá mais um tempo, um número limitado de vezes.
    private static func postpone(_ state: inout TurretState) {
        guard state.lockTimer > 0, state.lockResets < lockResetLimit else { return }
        state.lockTimer = 0
        state.lockResets += 1
    }

    // MARK: Assentar

    private static func spawn(shapes: [TurretShape], width: Int, random: inout SeededGenerator) -> TurretStone {
        let shape = shapes[random.int(below: shapes.count)]
        var stone = TurretStone(shape: shape, x: 0, y: 0)
        stone.x = (width - stone.width) / 2
        return stone
    }

    private static func settle(_ state: inout TurretState) {
        let stone = state.stone
        let shape = Set(stone.cells)
        var isAboveTop = false
        for offset in stone.cells {
            let row = stone.y + offset.y
            guard row >= 0 else {
                isAboveTop = true
                continue
            }
            var links: TurretCell.Links = []
            if shape.contains(TurretOffset(offset.x, offset.y - 1)) { links.insert(.up) }
            if shape.contains(TurretOffset(offset.x + 1, offset.y)) { links.insert(.right) }
            if shape.contains(TurretOffset(offset.x, offset.y + 1)) { links.insert(.down) }
            if shape.contains(TurretOffset(offset.x - 1, offset.y)) { links.insert(.left) }
            state.cells[row * state.width + state.wrapped(stone.x + offset.x)] =
                TurretCell(stone: state.count, links: links)
        }
        let cleared = clearCourses(&state)
        state.courses += cleared
        state.score += points[min(cleared, points.count - 1)] * state.level
        state.fallTimer = 0
        state.lockTimer = 0
        state.lockResets = 0
        state.isLowering = false
        // A próxima pedra não herda o lado segurado sem esperar de novo.
        state.heldTicks = 0
        state.stone = spawn(shapes: state.stones.shapes, width: state.width, random: &state.random)
        state.count += 1
        state.deepest = state.stone.y + state.stone.height
        if isAboveTop || !fits(state.stone, moved: 0, 0, in: state) {
            state.isOver = true
        } else if let aimed = state.aimed {
            _ = aim(&state, at: aimed)
        }
    }

    /// Tira as fiadas cheias, desce o que está acima e corta as ligações que passavam por elas.
    private static func clearCourses(_ state: inout TurretState) -> Int {
        let width = state.width
        var rows = stride(from: 0, to: state.cells.count, by: width).map { Array(state.cells[$0..<($0 + width)]) }
        let full = rows.indices.filter { rows[$0].allSatisfy { $0 != nil } }
        guard !full.isEmpty else { return 0 }
        for row in full {
            if row > 0 { for column in 0..<width { rows[row - 1][column]?.links.remove(.down) } }
            if row + 1 < rows.count { for column in 0..<width { rows[row + 1][column]?.links.remove(.up) } }
        }
        let kept = rows.indices.filter { !full.contains($0) }.map { rows[$0] }
        let empty = Array(repeating: [TurretCell?](repeating: nil, count: width), count: full.count)
        state.cells = (empty + kept).flatMap { $0 }
        return full.count
    }
}
