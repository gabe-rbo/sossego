import SuiteCore

/// Ilhéu: erga uma vila numa ilha; cada obra vale pelo que tem em volta.
public enum IsletRules: GameRules {
    public typealias Options = IsletOptions
    public typealias State = IsletState
    public typealias Move = IsletMove

    public static let rulesVersion = 2
    public static let defaultOptions = IsletOptions()

    /// Até onde uma obra enxerga, contando na diagonal.
    public static let reach = 2

    static let firstGoal = 12

    public static func newGame(options: IsletOptions, seed: UInt64) throws -> IsletState {
        var random = SeededGenerator(seed: seed)
        let grounds = island(&random)
        var state = IsletState(
            difficulty: options.difficulty, grounds: grounds,
            buildings: Array(repeating: nil, count: grounds.count),
            hand: Array(repeating: 0, count: Building.allCases.count),
            goal: firstGoal, step: firstGoal, random: random)
        add(Pack([.house, .house, .house, .farm, .farm, .market]), to: &state)
        return state
    }

    public static func status(of state: IsletState) -> GameStatus {
        if state.isOver { return .finished(.lost) }
        if !state.offer.isEmpty || state.canSail { return .playing }
        return Building.allCases.contains { state.count($0) > 0 && hasRoom(for: $0, in: state) }
            ? .playing : .finished(.lost)
    }

    public static func applying(_ move: IsletMove, to state: IsletState) -> IsletState? {
        guard status(of: state) == .playing else { return nil }
        var next = state
        switch move {
        case .build(let building, let point):
            guard state.offer.isEmpty, state.count(building) > 0, canBuild(building, at: point, in: state)
            else { return nil }
            let gained = value(of: building, at: point, in: state).total
            next.buildings[IsletState.size.index(point)] = building
            next.hand[building.rawValue] -= 1
            next.score += gained
            next.islandScore += gained
        case .take(let number):
            guard state.offer.indices.contains(number) else { return nil }
            add(state.offer[number], to: &next)
            next.offer = []
        case .sail:
            guard state.offer.isEmpty, state.canSail else { return nil }
            next.island += 1
            next.islandScore = 0
            next.grounds = island(&next.random)
            next.buildings = Array(repeating: nil, count: next.grounds.count)
            add(Pack([.house, .house, .farm]), to: &next)
        case .finish:
            guard state.offer.isEmpty else { return nil }
            next.isOver = true
        }
        offerIfReached(&next)
        return next
    }

    /// Chegar a outra ilha mostra um terreno que estava escondido.
    public static func reveals(_ move: IsletMove, from old: IsletState, to new: IsletState) -> Bool {
        move == .sail
    }

    private static func add(_ pack: Pack, to state: inout IsletState) {
        for building in pack.buildings { state.hand[building.rawValue] += 1 }
    }

    private static func offerIfReached(_ state: inout IsletState) {
        guard state.offer.isEmpty, state.score >= state.goal else { return }
        state.offer = Array(state.random.shuffled(Pack.all).prefix(2))
        state.step += state.difficulty.rise
        state.goal += state.step
    }

    // MARK: Construção

    public static func canBuild(_ building: Building, at point: GridPoint, in state: IsletState) -> Bool {
        guard IsletState.size.contains(point) else { return false }
        let index = IsletState.size.index(point)
        return state.buildings[index] == nil && building.grounds.contains(state.grounds[index])
    }

    public static func hasRoom(for building: Building, in state: IsletState) -> Bool {
        IsletState.size.points.contains { canBuild(building, at: $0, in: state) }
    }

    /// Quanto a obra renderia ali, e o que cada vizinho contribui.
    public static func value(
        of building: Building, at point: GridPoint, in state: IsletState
    ) -> (total: Int, parts: [(point: GridPoint, points: Int)]) {
        var parts: [(point: GridPoint, points: Int)] = []
        for row in -reach...reach {
            for column in -reach...reach where row != 0 || column != 0 {
                let other = GridPoint(point.row + row, point.column + column)
                guard IsletState.size.contains(other) else { continue }
                let index = IsletState.size.index(other)
                let points = if let built = state.buildings[index] {
                    building.neighbours[built] ?? 0
                } else {
                    building.surroundings[state.grounds[index]] ?? 0
                }
                if points != 0 { parts.append((other, points)) }
            }
        }
        return (building.base + parts.reduce(0) { $0 + $1.points }, parts)
    }

    // MARK: A ilha

    /// Uma ilha de contorno irregular, com praia, matas e pedreiras.
    static func island(_ random: inout SeededGenerator) -> [Ground] {
        let size = IsletState.size
        // Manchas redondas que, somadas, fazem a terra.
        let blobs = (0..<4).map { number in
            (row: 3 + random.int(below: 5), column: 3 + random.int(below: 7),
             radius: number == 0 ? 4 : 3)
        }
        var grounds = size.points.map { point -> Ground in
            let inside = point.row > 0 && point.row < size.rows - 1
                && point.column > 0 && point.column < size.columns - 1
            let isLand = inside && blobs.contains { blob in
                let row = point.row - blob.row, column = point.column - blob.column
                return row * row + column * column <= blob.radius * blob.radius
            }
            return isLand ? .grass : .sea
        }
        // Onde a terra encontra o mar, areia.
        let land = grounds
        for point in size.points where land[size.index(point)] == .grass {
            if size.neighbors(of: point).contains(where: { land[size.index($0)] == .sea }) {
                grounds[size.index(point)] = .sand
            }
        }
        for (ground, clusters) in [(Ground.woods, 3), (Ground.rock, 2)] {
            for _ in 0..<clusters {
                let open = size.points.filter { grounds[size.index($0)] == .grass }
                guard var point = random.element(of: open) else { break }
                for _ in 0..<(ground == .woods ? 4 : 3) {
                    if size.contains(point), grounds[size.index(point)] == .grass { grounds[size.index(point)] = ground }
                    point = point.moved(GridDirection.allCases[random.int(below: 4)])
                }
            }
        }
        return grounds
    }
}
