import SuiteCore

public enum NascenteMove: Codable, Equatable, Hashable, Sendable {
    case step(from: Int, to: Int)
    case strike(from: Int, to: Int)
    /// A tropa que está em uma nascente funda uma vila.
    case found(Int)
    /// A tropa que está em uma vila alheia, ou sem povo, fica com ela.
    case take(Int)
    case recruit(UnitKind, at: Int)
    case work(Work, at: Int)
    case study(Skill)
    case choose(Reward)
    case endTurn
    /// Nas salas: alguém fez algo que quem olha não viu. Nunca é uma jogada legal.
    case unseen
}

public enum NascenteRules: MultiplayerRules {
    public typealias Options = NascenteOptions
    public typealias State = NascenteState
    public typealias Move = NascenteMove
    /// A partida como o lugar a vê, contada a partir dele: nela, ele é sempre o lugar 0.
    public typealias Observation = NascenteState

    public static let rulesVersion = 1
    public static let defaultOptions = NascenteOptions()

    public static let foundingCost = 4
    static let openingFood = 7

    // MARK: Começo

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var state = try newRoomGame(options: options, seed: seed)
        state.isPerson[0] = true
        return state
    }

    /// Sem ninguém marcado como pessoa: quem está na sala é dito depois.
    public static func newRoomGame(options: Options, seed: UInt64) throws -> State {
        guard options.isValid else { throw NascenteError.badOptions }
        var random = SeededGenerator(seed: seed)
        let map = try MapMaker(options: options, random: &random)
        let players = options.players, count = options.grid.count, first = random.int(below: players)
        let origin = Array(random.shuffled(0..<4).prefix(players))
        var state = State(
            options: options, terrain: map.terrain, goods: map.goods, works: Array(repeating: nil, count: count),
            owner: Array(repeating: -1, count: count), home: Array(repeating: -1, count: count),
            seen: Array(repeating: TileSet(), count: players),
            // Quem joga depois começa com um pouco mais.
            food: (0..<players).map { openingFood + ($0 - first + players) % players },
            skills: origin.map { Skill.first(of: $0).bit }, lessons: Array(repeating: 0, count: players),
            prestige: origin.map { Skill.first(of: $0).prestige }, origin: origin,
            isAlive: Array(repeating: true, count: players), isPerson: Array(repeating: false, count: players), turn: first, first: first)
        for seat in 0..<players {
            let capital = map.capitals[seat]
            settle(seat, at: capital, isCapital: true, &state)
            let exits = state.grid.neighbors[capital].filter { state.terrain[$0] == .field }
            add(.spear, of: seat, at: capital, home: capital, &state)
            add(.scout, of: seat, at: random.element(of: exits)!, home: capital, &state)
        }
        for index in state.troops.indices { (state.troops[index].hasMoved, state.troops[index].hasStruck) = (false, false) }
        state.news = []
        return state
    }

    // MARK: Jogadas

    public static func applying(_ move: Move, to old: State) -> State? {
        var state = old
        return play(move, &state) ? state : nil
    }

    /// Devolve falso, sem garantir como fica `state`, se a jogada for ilegal.
    static func play(_ move: Move, _ state: inout State) -> Bool {
        if case .choose(let reward) = move { return choose(reward, &state) }
        guard state.phase == .act else { return false }
        let seat = state.turn, tiles = state.terrain.indices
        switch move {
        case .step(let from, let to):
            guard let index = state.index(ofTroop: from), state.troops[index].owner == seat, state.reach(of: state.troops[index]).contains(to) else { return false }
            state.troops[index].hasMoved = true
            walk(index, to: to, &state)

        case .strike(let from, let to):
            guard let troop = state.troop(at: from), troop.owner == seat, let target = state.targets(of: troop).first(where: { $0.tile == to }) else { return false }
            strike(troop, target, &state)

        case .found(let tile):
            guard let index = state.index(ofTroop: tile), state.troops[index].owner == seat, !state.troops[index].hasStruck,
                  state.goods[tile] == .spring, state.food[seat] >= foundingCost else { return false }
            state.food[seat] -= foundingCost
            (state.troops[index].hasMoved, state.troops[index].hasStruck) = (true, true)
            settle(seat, at: tile, isCapital: false, &state)
            tell(.founded(seat, at: tile), at: [tile], &state)

        case .take(let tile):
            guard let index = state.index(ofTroop: tile), state.troops[index].owner == seat, !state.troops[index].hasStruck,
                  let village = state.village(at: tile), village.owner != seat,
                  // Uma vila de outro povo cai na vez seguinte à chegada, e ele tem uma vez para reagir.
                  village.owner < 0 || !state.troops[index].hasMoved else { return false }
            (state.troops[index].hasMoved, state.troops[index].hasStruck) = (true, true)
            take(village, for: seat, &state)

        case .recruit(let kind, let tile):
            guard let village = state.village(at: tile), village.owner == seat, state.troop(at: tile) == nil,
                  kind.skill.map({ state.knows($0, seat) }) ?? true, state.food[seat] >= kind.stats.cost,
                  state.supported(by: tile) < village.capacity else { return false }
            state.food[seat] -= kind.stats.cost
            add(kind, of: seat, at: tile, home: tile, &state)

        case .work(let work, let tile):
            guard tiles.contains(tile), canDo(work, at: tile, state) else { return false }
            state.food[seat] -= work.cost
            perform(work, at: tile, &state)

        case .study(let skill):
            guard state.canStudy(skill, seat) else { return false }
            let cost = state.cost(of: skill, for: seat)
            guard state.food[seat] >= cost else { return false }
            state.food[seat] -= cost
            state.skills[seat] |= skill.bit
            state.lessons[seat] = max(0, state.lessons[seat] - 1)
            state.prestige[seat] += skill.prestige
            // Só quem aprendeu sabe.
            state.news.append(News(event: .learned(seat, skill), round: state.round, witnesses: 1 << UInt8(seat)))

        case .endTurn: pass(&state)
        case .choose, .unseen: return false
        }
        return true
    }

    /// Se quem joga pode pagar e fazer este trabalho nesta casa.
    static func canDo(_ work: Work, at tile: Int, _ state: State) -> Bool {
        let seat = state.turn
        guard state.phase == .act, state.food[seat] >= work.cost else { return false }
        return canPlace(work, at: tile, state)
    }

    /// O mesmo, sem olhar os víveres.
    public static func canPlace(_ work: Work, at tile: Int, _ state: State) -> Bool {
        let seat = state.turn
        guard state.seen[seat].contains(tile) else { return false }
        let isMine = Int(state.owner[tile]) == seat
        if work == .road {
            return (isMine || state.owner[tile] < 0) && !state.roads.contains(tile) && state.knows(.roads, seat)
                && state.isPassable(tile, for: seat) && state.village(at: tile) == nil
        }
        if work == .wall || work == .feast {
            guard let village = state.village(at: tile), village.owner == seat, !state.isBesieged(village) else { return false }
            return work == .wall ? !village.hasWall && state.knows(.forge, seat) : !village.hasFeasted && village.needed != nil && state.knows(.feasts, seat)
        }
        // Um inimigo na casa, ou na vila dela, para o trabalho.
        guard isMine, state.works[tile] == nil, state.troop(at: tile).map({ $0.owner == seat }) ?? true,
              let village = state.village(at: Int(state.home[tile])), !state.isBesieged(village) else { return false }
        switch work {
        case .gather:
            return switch state.goods[tile] {
            case .fruit, .game: true
            case .fish: state.knows(.fishing, seat)
            default: false
            }
        case .farm: return state.goods[tile] == .soil && state.knows(.farming, seat)
        case .mine: return state.goods[tile] == .ore && state.knows(.mining, seat)
        case .market:
            return state.goods[tile] == .none && (state.terrain[tile] == .field || state.terrain[tile] == .wood) && state.knows(.trade, seat)
                && tile != village.tile && !state.grid.disk(village.tile, 2).contains { state.works[$0] == .market && Int(state.home[$0]) == village.tile }
        case .road, .wall, .feast: return false
        }
    }

    private static func perform(_ work: Work, at tile: Int, _ state: inout State) {
        switch work {
        case .road: state.roads.insert(tile)
        case .wall: state.villages[state.index(ofVillage: tile)!].hasWall = true
        case .feast: state.villages[state.index(ofVillage: tile)!].hasFeasted = true
        case .gather: state.goods[tile] = .none
        case .farm, .mine, .market: (state.goods[tile], state.works[tile]) = (.none, work)
        }
        if work.growth > 0 { grow(state.index(ofVillage: Int(state.home[tile]))!, by: work.growth, &state) }
    }

    // MARK: Vilas

    private static func grow(_ index: Int, by count: Int, _ state: inout State) {
        state.villages[index].growth += count
        let village = state.villages[index]
        guard let needed = village.needed, village.growth >= needed else { return }
        state.villages[index].growth -= needed
        state.villages[index].level += 1
        state.prestige[village.owner] += 15
        state.phase = .choose(village: village.tile)
        tell(.grew(village.owner, at: village.tile, level: village.level + 1), at: [village.tile], &state)
    }

    private static func choose(_ reward: Reward, _ state: inout State) -> Bool {
        guard case .choose(let tile) = state.phase, let index = state.index(ofVillage: tile), Reward.choices(level: state.villages[index].level).contains(reward) else { return false }
        let seat = state.turn
        state.phase = .act
        switch reward {
        case .granary: state.villages[index].bonus += 1
        case .bounty: state.food[seat] += Reward.bountyFood
        case .palisade: state.villages[index].hasWall = true
        case .school: state.lessons[seat] += Reward.schoolLessons
        case .borders: claim(state.villages[index], radius: 2, &state)
        case .square: state.villages[index].bonus += 2
        case .monument:
            state.villages[index].bonus += 1
            state.prestige[seat] += 40
        case .barracks:
            // Um guarda na vila, ou ao lado se ela estiver ocupada.
            let place = ([tile] + state.grid.neighbors[tile]).first { state.seen[seat].contains($0) && state.isPassable($0, for: seat) && state.troop(at: $0) == nil }
            if let place { add(.guardian, of: seat, at: place, home: tile, &state) } else { state.food[seat] += UnitKind.guardian.stats.cost }
        }
        // Os moradores que sobraram podem bastar para outro nível.
        grow(index, by: 0, &state)
        return true
    }

    private static func settle(_ seat: Int, at tile: Int, isCapital: Bool, _ state: inout State) {
        let village = Village(tile: tile, owner: seat, isCapital: isCapital)
        state.villages.insert(village, at: state.villages.firstIndex { $0.tile > tile } ?? state.villages.count)
        state.goods[tile] = .none
        state.prestige[seat] += 40
        claim(village, radius: 1, &state)
        look(from: tile, radius: 2, for: seat, &state)
    }

    private static func claim(_ village: Village, radius: Int, _ state: inout State) {
        for tile in state.grid.disk(village.tile, radius) where state.owner[tile] < 0 && state.home[tile] < 0 {
            (state.owner[tile], state.home[tile]) = (Int8(village.owner), Int16(village.tile))
            state.prestige[village.owner] += 3
        }
        look(from: village.tile, radius: radius, for: village.owner, &state)
    }

    /// O que uma vila vale em prestígio, com o território.
    private static func worth(_ village: Village, _ state: State) -> Int {
        40 + 15 * (village.level - 1) + 3 * state.home.count { Int($0) == village.tile }
    }

    private static func take(_ village: Village, for seat: Int, _ state: inout State) {
        let old = village.owner, index = state.index(ofVillage: village.tile)!, value = worth(village, state)
        if old >= 0 { state.prestige[old] -= value }
        state.prestige[seat] += value
        hand(index, to: seat, &state)
        state.villages[index].hasWall = false
        // As tropas que ela sustentava seguem com o povo delas, sem casa.
        for other in state.troops.indices where state.troops[other].home == village.tile { state.troops[other].home = State.nowhere }
        let taker = state.index(ofTroop: village.tile)!
        state.troops[taker].home = village.tile
        look(from: village.tile, radius: 2, for: seat, &state)
        tell(.took(seat, from: old, at: village.tile), at: [village.tile], &state)
        if village.isCapital, old >= 0 {
            state.villages[index].isCapital = false
            fall(old, by: seat, &state)
        }
    }

    private static func hand(_ index: Int, to seat: Int, _ state: inout State) {
        let tile = state.villages[index].tile
        state.villages[index].owner = seat
        for place in state.home.indices where Int(state.home[place]) == tile { state.owner[place] = Int8(seat) }
    }

    /// Sem a capital, o povo cai: as tropas somem e as outras vilas ficam para quem chegar.
    private static func fall(_ seat: Int, by winner: Int, _ state: inout State) {
        state.isAlive[seat] = false
        state.food[seat] = 0
        state.troops.removeAll { $0.owner == seat }
        for index in state.villages.indices where state.villages[index].owner == seat { hand(index, to: State.nobody, &state) }
        state.prestige[winner] += 50
        state.news.append(News(event: .fell(seat, by: winner), round: state.round, witnesses: .max))
        let alive = state.seats.filter { state.isAlive[$0] }
        if alive.count == 1 { state.phase = .over(winners: alive) } else if state.isPerson.contains(true), !alive.contains(where: { state.isPerson[$0] }) { count(&state) }
    }

    // MARK: Tropas

    private static func add(_ kind: UnitKind, of seat: Int, at tile: Int, home: Int, _ state: inout State) {
        insert(Troop(tile: tile, owner: seat, kind: kind, home: home, hasMoved: true, hasStruck: true), &state)
        state.prestige[seat] += kind.stats.cost
        look(from: tile, radius: sight(kind, at: tile, state), for: seat, &state)
    }

    private static func insert(_ troop: Troop, _ state: inout State) {
        state.troops.insert(troop, at: state.troops.firstIndex { $0.tile > troop.tile } ?? state.troops.count)
    }

    private static func walk(_ index: Int, to tile: Int, _ state: inout State) {
        var troop = state.troops.remove(at: index)
        // Cada casa por onde passou também mostra as vizinhas: basta olhar de onde parou, com o alcance da tropa.
        troop.tile = tile
        insert(troop, &state)
        look(from: tile, radius: sight(troop.kind, at: tile, state), for: troop.owner, &state)
    }

    private static func sight(_ kind: UnitKind, at tile: Int, _ state: State) -> Int {
        max(kind.stats.sight, state.terrain[tile] == .hill ? 2 : 1)
    }

    private static func look(from tile: Int, radius: Int, for seat: Int, _ state: inout State) {
        for place in state.grid.disk(tile, radius) where state.seen[seat].insert(place) { state.prestige[seat] += 1 }
    }

    private static func strike(_ troop: Troop, _ target: Troop, _ state: inout State) {
        let result = state.forecast(troop, on: target)
        // Quem é atacado descobre de onde veio o golpe.
        look(from: troop.tile, radius: 0, for: target.owner, &state)
        tell(.struck(result), at: [troop.tile, target.tile], &state)
        let attacker = state.index(ofTroop: troop.tile)!
        state.troops[attacker].health -= result.answer
        (state.troops[attacker].hasMoved, state.troops[attacker].hasStruck) = (true, true)
        state.troops[state.index(ofTroop: target.tile)!].health -= result.damage
        if result.killsDefender {
            remove(target.tile, &state)
            // De perto, quem vence ocupa a casa.
            if troop.kind.stats.range == 1, state.isPassable(target.tile, for: troop.owner) { walk(state.index(ofTroop: troop.tile)!, to: target.tile, &state) }
        }
        if result.killsAttacker { remove(troop.tile, &state) }
    }

    private static func remove(_ tile: Int, _ state: inout State) {
        let troop = state.troops.remove(at: state.index(ofTroop: tile)!)
        state.prestige[troop.owner] -= troop.kind.stats.cost
    }

    // MARK: Vez

    private static func pass(_ state: inout State) {
        let players = state.options.players
        rest(state.turn, &state)
        var place = (state.turn - state.first + players) % players
        repeat {
            place += 1
            if place == players {
                // A partida só acaba depois que todos jogaram o mesmo número de vezes.
                guard state.round < state.options.rounds else { return count(&state) }
                (place, state.round) = (0, state.round + 1)
                state.news.removeAll { $0.round < state.round - 1 }
            }
            state.turn = (state.first + place) % players
        } while !state.isAlive[state.turn]
        state.food[state.turn] += state.income(state.turn)
        for index in state.villages.indices { state.villages[index].hasFeasted = false }
        resist(state.turn, &state)
        for index in state.troops.indices where state.troops[index].owner == state.turn { (state.troops[index].hasMoved, state.troops[index].hasStruck) = (false, false) }
    }

    /// No começo da vez do povo cercado, os moradores ferem quem entrou nas vilas dele.
    private static func resist(_ seat: Int, _ state: inout State) {
        for village in state.villages where village.owner == seat && state.isBesieged(village) {
            let index = state.index(ofTroop: village.tile)!
            state.troops[index].health -= village.militia
            let isDead = state.troops[index].health <= 0
            tell(.resisted(seat, at: village.tile, damage: village.militia, kills: isDead), at: [village.tile], &state)
            if isDead { remove(village.tile, &state) }
        }
    }

    /// Quem não andou nem lutou se recupera, mais depressa em casa.
    private static func rest(_ seat: Int, _ state: inout State) {
        for index in state.troops.indices {
            let troop = state.troops[index]
            // Dentro de uma vila alheia ninguém descansa.
            guard troop.owner == seat, !troop.hasMoved, !troop.hasStruck, state.village(at: troop.tile).map({ $0.owner == seat }) ?? true else { continue }
            state.troops[index].health = min(UnitKind.health, troop.health + (Int(state.owner[troop.tile]) == seat ? 7 : 4))
        }
    }

    private static func count(_ state: inout State) {
        let alive = state.seats.filter { state.isAlive[$0] }, most = alive.map(state.standing).max()
        state.phase = .over(winners: alive.filter { state.standing($0) == most })
    }

    /// Conta o acontecimento a quem já descobriu todas estas casas.
    private static func tell(_ event: Event, at tiles: [Int], _ state: inout State) {
        var witnesses: UInt8 = 0
        for seat in state.seats where tiles.allSatisfy(state.seen[seat].contains) { witnesses |= 1 << UInt8(seat) }
        state.news.append(News(event: event, round: state.round, witnesses: witnesses))
    }

    // MARK: Consultas

    public static func status(of state: State) -> GameStatus {
        guard case .over(let winners) = state.phase else { return .playing }
        return .finished(.won(by: winners.map(Seat.init)))
    }

    public static func seatToMove(in state: State) -> Seat? { state.isOver ? nil : Seat(state.turn) }

    public static func observation(of state: State, for seat: Seat) -> Observation { view(of: state, for: seat) }

    /// Descobrir casas e passar a vez mostram algo que estava escondido.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool { move == .endTurn || old.seen != new.seen }

    public static func legalMoves(in state: State) -> [Move] {
        let seat = state.turn
        switch state.phase {
        case .over: return []
        case .choose(let tile): return Reward.choices(level: state.village(at: tile)!.level).map { .choose($0) }
        case .act: break
        }
        var moves: [Move] = []
        for troop in state.troops where troop.owner == seat {
            moves += state.targets(of: troop).map { .strike(from: troop.tile, to: $0.tile) }
            for move in [Move.found(troop.tile), .take(troop.tile)] where applying(move, to: state) != nil { moves.append(move) }
            moves += state.reach(of: troop).map { .step(from: troop.tile, to: $0) }
        }
        for village in state.villages where village.owner == seat {
            moves += UnitKind.allCases.map { .recruit($0, at: village.tile) }.filter { applying($0, to: state) != nil }
        }
        for work in Work.allCases { moves += state.terrain.indices.filter { canDo(work, at: $0, state) }.map { .work(work, at: $0) } }
        moves += Skill.allCases.filter { state.canStudy($0, seat) && state.food[seat] >= state.cost(of: $0, for: seat) }.map { .study($0) }
        return moves + [.endTurn]
    }
}
