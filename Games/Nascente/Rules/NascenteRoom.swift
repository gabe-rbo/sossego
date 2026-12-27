import SuiteCore

extension NascenteRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// A partida só acaba antes da hora se todas as pessoas caírem.
    public static func seating(_ people: Set<Int>, in state: State) -> State? {
        let isPerson = state.seats.map(people.contains)
        guard isPerson != state.isPerson else { return nil }
        var next = state
        next.isPerson = isPerson
        return next
    }

    /// O que o lugar descobriu, contado a partir dele. Do resto não vai nada: nem o terreno, nem víveres e saberes
    /// alheios, nem a vila de onde veio uma tropa.
    public static func view(of state: State, for seat: Seat) -> State {
        let me = seat.index, players = state.options.players
        func turned(_ old: Int) -> Int { old < 0 ? old : (old - me + players) % players }
        var view = state
        view.turn = turned(state.turn)
        view.first = turned(state.first)
        view.prestige = state.prestige.rotated(from: me)
        view.origin = state.origin.rotated(from: me)
        view.isAlive = state.isAlive.rotated(from: me)
        view.isPerson = state.isPerson.rotated(from: me)
        if me != 0 {
            for index in view.villages.indices { view.villages[index].owner = turned(view.villages[index].owner) }
            for index in view.troops.indices { view.troops[index].owner = turned(view.troops[index].owner) }
            for tile in view.owner.indices where view.owner[tile] >= 0 { view.owner[tile] = Int8(turned(Int(view.owner[tile]))) }
        }
        view.news = state.news.filter { $0.witnesses & 1 << UInt8(me) != 0 }.map { News(event: $0.event.turned(turned), round: $0.round, witnesses: 1) }
        // No fim, o mapa inteiro aparece.
        if case .over(let winners) = state.phase {
            view.phase = .over(winners: winners.map(turned))
            view.food = state.food.rotated(from: me)
            view.skills = state.skills.rotated(from: me)
            view.lessons = state.lessons.rotated(from: me)
            view.seen = Array(repeating: TileSet(all: state.grid.count), count: players)
            return view
        }
        let seen = state.seen[me]
        for tile in state.terrain.indices where !seen.contains(tile) {
            (view.terrain[tile], view.goods[tile], view.works[tile], view.owner[tile], view.home[tile]) = (.unknown, .none, nil, -1, -1)
        }
        var roads = TileSet()
        for tile in state.terrain.indices where seen.contains(tile) && state.roads.contains(tile) { roads.insert(tile) }
        view.roads = roads
        view.villages.removeAll { !seen.contains($0.tile) }
        view.troops.removeAll { !seen.contains($0.tile) }
        for index in view.troops.indices where view.troops[index].owner != 0 { view.troops[index].home = State.nowhere }
        for tile in view.home.indices where view.home[tile] >= 0 && !seen.contains(Int(view.home[tile])) { view.home[tile] = -1 }
        func only<T>(_ values: [T], _ blank: T) -> [T] { [values[me]] + Array(repeating: blank, count: players - 1) }
        view.food = only(state.food, 0)
        view.skills = only(state.skills, 0)
        view.lessons = only(state.lessons, 0)
        view.seen = only(state.seen, TileSet())
        // Que uma vila distante está escolhendo a melhoria já diria onde ela fica.
        if case .choose = state.phase, state.turn != me { view.phase = .act }
        return view
    }

    public static func shownMove(_ move: Move, by author: Seat, to viewer: Seat, in state: State) -> Move {
        guard author != viewer else { return move }
        let seen = state.seen[viewer.index]
        return switch move {
        case .step(let from, let to), .strike(let from, let to): seen.contains(from) && seen.contains(to) ? move : .unseen
        case .found(let tile), .take(let tile), .recruit(_, let tile), .work(_, let tile): seen.contains(tile) ? move : .unseen
        case .study, .choose, .unseen: .unseen
        case .endTurn: move
        }
    }

    /// A tela já mostra a jogada se ela não descobre nada nem depende do que está escondido.
    public static func isPredictable(_ move: Move, in view: State) -> Bool {
        switch move {
        case .endTurn, .take, .found, .unseen: false
        case .step, .strike, .recruit, .work, .study, .choose: applying(move, to: view).map { $0.seen == view.seen && !$0.isOver } ?? false
        }
    }
}

extension Event {
    fileprivate func turned(_ seat: (Int) -> Int) -> Self {
        switch self {
        case .founded(let who, let tile): return .founded(seat(who), at: tile)
        case .took(let who, let old, let tile): return .took(seat(who), from: seat(old), at: tile)
        case .grew(let who, let tile, let level): return .grew(seat(who), at: tile, level: level)
        case .struck(var strike):
            (strike.attacker, strike.defender) = (seat(strike.attacker), seat(strike.defender))
            return .struck(strike)
        case .resisted(let who, let tile, let damage, let kills): return .resisted(seat(who), at: tile, damage: damage, kills: kills)
        case .fell(let who, let by): return .fell(seat(who), by: seat(by))
        case .learned(let who, let skill): return .learned(seat(who), skill)
        }
    }
}
