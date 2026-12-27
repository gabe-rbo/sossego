import SuiteCore

/// Um adversário. Todos os níveis recebem a mesma visão que uma pessoa teria no lugar deles, sem víveres nem tropas a
/// mais: o que muda é o quanto erram ao comparar o que podem fazer, e quantas vezes passam a vez deixando algo por fazer.
public struct NascenteComputer: ComputerPlayer {
    public typealias Rules = NascenteRules

    /// Erro ao comparar, como fração do valor de cada opção.
    let noise: Double
    /// De cada mil jogadas, quantas viram passar a vez.
    let lapses: Int

    public init(level: ComputerLevel) {
        (noise, lapses) = switch level {
        case .iniciante: (2.2, 130)
        case .casual: (1.6, 55)
        case .intermediario: (0.9, 15)
        case .forte: (0.4, 0)
        case .mestre: (0, 0)
        }
    }

    init(noise: Double, lapses: Int = 0) { (self.noise, self.lapses) = (noise, lapses) }

    public func chooseMove(from view: NascenteState, seat: Seat, random: inout SeededGenerator) throws -> NascenteMove {
        guard !view.isOver else { throw CancellationError() }
        let move = Advisor(view, noise: noise).next(&random)
        return switch move {
        // Fundar, tomar e escolher uma melhoria ninguém esquece.
        case .found, .take, .choose: move
        default: lapses > 0 && random.int(below: 1000) < lapses ? .endTurn : move
        }
    }
}

/// O que fazer em uma posição vista do lugar 0. Tudo é medido em prestígio.
struct Advisor {
    let state: NascenteState
    let noise: Double
    private let grid: HexGrid
    private let left: Double
    private let mine: [Troop], enemies: [Troop]
    /// Quanto vale render um víver a mais por vez até o fim.
    private let flow: Double

    init(_ state: NascenteState, noise: Double) {
        self.state = state
        self.noise = noise
        grid = state.grid
        left = Double(state.options.rounds - state.round)
        flow = min(left, 14) * 0.7
        mine = state.troops.filter { $0.owner == 0 }
        enemies = state.troops.filter { $0.owner != 0 }
    }

    private func blur(_ value: Double, _ random: inout SeededGenerator) -> Double {
        noise == 0 ? value : value + abs(value) * noise * (Double(random.int(below: 2001)) / 1000 - 1)
    }

    func next(_ random: inout SeededGenerator) -> NascenteMove {
        if case .choose(let tile) = state.phase { return .choose(reward(for: state.village(at: tile)!, &random)) }
        for troop in mine where !troop.hasStruck {
            if state.goods[troop.tile] == .spring, state.food[0] >= NascenteRules.foundingCost, left > 1 { return .found(troop.tile) }
            if let village = state.village(at: troop.tile), village.owner != 0, village.owner < 0 || !troop.hasMoved { return .take(troop.tile) }
        }
        return fight(&random) ?? spend(&random) ?? march(&random) ?? .endTurn
    }

    // MARK: Melhorias

    private func reward(for village: Village, _ random: inout SeededGenerator) -> Reward {
        func worth(_ reward: Reward) -> Double {
            switch reward {
            case .granary: flow
            case .bounty: Double(Reward.bountyFood) * 1.8
            case .palisade: pressure(on: village) * 8 + 4
            case .school: left > 2 ? 15 : 0
            case .borders: Double(grid.disk(village.tile, 2).reduce(0) { $0 + (state.owner[$1] < 0 ? (state.goods[$1] == .none ? 3 : 8) : 0) })
            case .square: 2 * flow
            case .monument: 40 + flow
            case .barracks: 12 + pressure(on: village) * 12 + (state.options.aim == .conquest ? 30 : 0)
            }
        }
        let options = Reward.choices(level: village.level).map { ($0, blur(worth($0), &random)) }
        return options[0].1 >= options[1].1 ? options[0].0 : options[1].0
    }

    /// Força inimiga perto da vila, menos a própria.
    private func pressure(on village: Village) -> Double {
        func weight(_ troops: [Troop]) -> Double {
            troops.reduce(0) { sum, troop in
                let distance = grid.distance(troop.tile, village.tile)
                return distance > 4 ? sum : sum + Double(troop.health) / 20 * Double(troop.kind.stats.attack) / 10 * (distance <= 2 ? 1 : 0.5)
            }
        }
        return max(0, weight(enemies) - weight(mine) * 0.7)
    }

    // MARK: Lutar

    private func price(_ troop: Troop) -> Double { Double(troop.kind.stats.cost) * 1.6 + 3 }

    private func worth(of strike: Strike, from troop: Troop, on target: Troop) -> Double {
        var value = Double(strike.damage) / 20 * price(target) - Double(strike.answer) / 20 * price(troop) * 0.9
        if strike.killsDefender { value += price(target) * 0.7 }
        if strike.killsAttacker { value -= price(troop) * 0.9 }
        // Quem está dentro de uma vila, ou ao lado de uma minha, pesa mais.
        if let village = state.village(at: target.tile) { value += village.owner == 0 ? (village.isCapital ? 60 : 20) : strike.killsDefender ? 8 : 2 }
        if state.villages.contains(where: { $0.owner == 0 && grid.distance($0.tile, target.tile) == 1 }) { value += strike.killsDefender ? 5 : 1.5 }
        return value
    }

    private func fight(_ random: inout SeededGenerator) -> NascenteMove? {
        guard !enemies.isEmpty else { return nil }
        var best: NascenteMove?, top = 0.8
        for troop in mine where !troop.hasStruck {
            let sieging = state.village(at: troop.tile).map { $0.owner != 0 } ?? false
            for target in state.targets(of: troop) {
                let result = state.forecast(troop, on: target)
                let value = blur(worth(of: result, from: troop, on: target), &random) - (sieging ? 30 : 0)
                if value > top { (best, top) = (.strike(from: troop.tile, to: target.tile), value) }
            }
            guard !troop.hasMoved, !sieging, troop.kind.strikesAfterMoving, !isNeeded(at: troop.tile) else { continue }
            let range = troop.kind.stats.range, near = enemies.filter { grid.distance($0.tile, troop.tile) <= range + 3 }
            guard !near.isEmpty else { continue }
            for tile in state.reach(of: troop) {
                for target in near where grid.distance(tile, target.tile) <= range {
                    var moved = troop
                    moved.tile = tile
                    let result = state.forecast(moved, on: target)
                    var value = worth(of: result, from: troop, on: target) - danger(at: tile, for: troop, without: result.killsDefender ? target.tile : nil) * 0.35
                    // De longe, melhor atirar de onde não chegam.
                    if range > 1 { value += Double(min(range, grid.distance(tile, target.tile))) * 0.3 }
                    value = blur(value, &random)
                    if value > top { (best, top) = (.step(from: troop.tile, to: tile), value) }
                }
            }
        }
        return best
    }

    /// O que se pode perder na vez dos outros parando ali.
    private func danger(at tile: Int, for troop: Troop, without dead: Int? = nil) -> Double {
        var standing = troop
        standing.tile = tile
        var loss = 0
        // Os moradores também ferem quem entra.
        if let village = state.village(at: tile), village.owner > 0 { loss += village.militia }
        for enemy in enemies where enemy.tile != dead {
            let stats = enemy.kind.stats
            guard grid.distance(enemy.tile, tile) <= stats.range + (enemy.kind.strikesAfterMoving ? max(1, stats.pace / 2) : 0) else { continue }
            loss += state.forecast(enemy, on: standing).damage
        }
        let share = min(1, Double(loss) / Double(troop.health))
        return share * share * price(troop)
    }

    /// Se a tropa guarda uma vila minha que ficaria aberta.
    private func isNeeded(at tile: Int) -> Bool {
        guard let village = state.village(at: tile), village.owner == 0 else { return false }
        return enemies.contains { grid.distance($0.tile, tile) <= max(village.isCapital ? 5 : 2, $0.kind.stats.pace / 2 + 1) }
    }

    // MARK: Gastar

    /// Quanto vale um morador novo nesta vila.
    private func growthValue(_ village: Village) -> Double {
        guard let needed = village.needed else { return 0 }
        return (10 + flow * 1.1) / Double(needed)
    }

    private func spend(_ random: inout SeededGenerator) -> NascenteMove? {
        let food = state.food[0]
        guard food >= 2 else { return nil }
        var best: NascenteMove?, top = 1.0
        func offer(_ move: NascenteMove, _ value: Double, cost: Int, slot: Double = 0, _ random: inout SeededGenerator) {
            guard cost <= food else { return }
            let rate = blur(value / (Double(cost) + slot), &random)
            if rate > top { (best, top) = (move, rate) }
        }
        let villages = state.villages.filter { $0.owner == 0 }
        // Guarda o que custa fundar, se há quem chegue lá na próxima vez.
        let springs = state.goods.indices.filter { state.goods[$0] == .spring && state.troop(at: $0).map { $0.owner == 0 } ?? true }
        let settlers = left > 3 ? min(springs.count, mine.count { troop in springs.contains { grid.distance($0, troop.tile) <= 2 } }) : 0
        let spare = food - (settlers > 0 ? NascenteRules.foundingCost : 0)

        // Defesa primeiro: uma vila vazia com inimigo perto.
        for village in villages where state.troop(at: village.tile) == nil {
            let threat = pressure(on: village)
            let explorers = mine.count { $0.kind == .scout || $0.kind == .spear }
            // Vazia e ao alcance de alguém, ela pode ser ocupada já na próxima vez.
            let isOpen = enemies.contains { grid.distance($0.tile, village.tile) <= $0.kind.stats.pace / 2 + 1 }
            let wanted = ((threat > 0.4 ? 9 * threat : 0) + (isOpen ? 12 : 0)) * (village.isCapital ? 2 : 1)
            for kind in UnitKind.allCases where kind.skill.map({ state.knows($0, 0) }) ?? true {
                guard state.supported(by: village.tile) < village.capacity else { break }
                let stats = kind.stats
                var value = Double(stats.cost) * (left <= 1 ? 1.05 : 0.6)
                switch kind {
                case .scout: value += explorers < 2 && left > 8 ? 5 : 0
                case .spear: value += wanted * 0.9 + (explorers < 2 + min(1, springs.count) && left > 4 ? 10 : 0)
                case .archer, .guardian: value += wanted
                case .rider: value += wanted * 0.8 + (springs.count > mine.count ? 6 : 0)
                case .engine: value += wanted * 0.4
                }
                // Tropas para tomar o que se conhece dos outros.
                let prey = state.villages.count { $0.owner > 0 }
                if prey > 0, left > 4, stats.attack >= 10 {
                    let ambition = state.options.aim == .conquest ? 2.4 : 1.6
                    value += ambition * Double(stats.cost + 3) * 1.3 * (mine.count < 3 + villages.count * 2 ? 1 : 0.35)
                }
                if stats.cost <= spare || wanted > 6 { offer(.recruit(kind, at: village.tile), value, cost: stats.cost, slot: left <= 1 ? 0 : 3, &random) }
            }
        }
        for tile in state.home.indices where state.owner[tile] == 0 {
            guard let village = villages.first(where: { $0.tile == Int(state.home[tile]) }) else { continue }
            let growth = growthValue(village)
            for work in [Work.gather, .farm, .mine, .market, .feast] where work.cost <= spare && NascenteRules.canDo(work, at: tile, state) {
                switch work {
                case .market:
                    let income = state.marketIncome(at: tile)
                    offer(.work(work, at: tile), Double(income) * flow, cost: work.cost, &random)
                default: offer(.work(work, at: tile), Double(work.growth) * growth + (work == .gather ? 0 : 2), cost: work.cost, &random)
                }
            }
        }
        if state.knows(.forge, 0) {
            for village in villages where !village.hasWall && spare >= Work.wall.cost && NascenteRules.canDo(.wall, at: village.tile, state) {
                offer(.work(.wall, at: village.tile), pressure(on: village) * (village.isCapital ? 16 : 9), cost: Work.wall.cost, &random)
            }
        }
        if let (tile, value) = nextRoad(villages), Work.road.cost <= spare { offer(.work(.road, at: tile), value, cost: Work.road.cost, &random) }
        for skill in Skill.allCases where state.canStudy(skill, 0) {
            let cost = state.cost(of: skill, for: 0)
            if cost <= spare { offer(.study(skill), Double(skill.prestige) + prospects(skill, villages) * 0.35, cost: cost, &random) }
        }
        return best
    }

    /// A próxima casa da estrada mais barata que liga outra vila à capital.
    private func nextRoad(_ villages: [Village]) -> (Int, Double)? {
        guard state.knows(.roads, 0), let capital = villages.first(where: \.isCapital) else { return nil }
        let linked = state.linked(0), gain = flow * (state.knows(.couriers, 0) ? 2 : 1)
        var best: (Int, Double)?
        for village in villages where !village.isCapital && !linked.contains(village.tile) {
            let field = travel(from: [capital.tile], forRoads: true)
            guard field[village.tile] < 5 else { continue }
            var tile = village.tile, missing: [Int] = []
            while tile != capital.tile, let next = grid.neighbors[tile].min(by: { field[$0] < field[$1] }), field[next] < field[tile] || next == capital.tile {
                tile = next
                if NascenteRules.canPlace(.road, at: tile, state) { missing.append(tile) }
            }
            guard let first = missing.first else { continue }
            let value = (gain + 3) / Double(missing.count)
            if value > best?.1 ?? 0 { best = (first, value) }
        }
        return best
    }

    /// O que um saber abre, e parte do que os seguintes do ramo abririam.
    private func prospects(_ skill: Skill, _ villages: [Village]) -> Double {
        var total = unlocks(skill, villages), share = 0.5, next = Skill(rawValue: skill.rawValue + 1)
        while let later = next, later.parent != nil, left > 4 {
            total += unlocks(later, villages) * share
            (share, next) = (share * 0.5, Skill(rawValue: later.rawValue + 1))
        }
        return total
    }

    /// O que um saber abriria no território que já se tem.
    private func unlocks(_ skill: Skill, _ villages: [Village]) -> Double {
        func goods(_ kind: Goods, _ growth: Double, _ cost: Double) -> Double {
            state.goods.indices.reduce(0) { sum, tile in
                guard state.goods[tile] == kind, state.owner[tile] == 0, let village = villages.first(where: { $0.tile == Int(state.home[tile]) }) else { return sum }
                return sum + max(0, growth * growthValue(village) - cost * 1.3)
            }
        }
        let threat = villages.reduce(0) { $0 + pressure(on: $1) }, prey = Double(state.villages.count { $0.owner > 0 })
        let war = (state.options.aim == .conquest ? 2.0 : 1) * min(left, 10) / 10
        return switch skill {
        case .farming: goods(.soil, 2, 4) + 3
        case .fishing: goods(.fish, 1, 2) + 3
        case .climbing: goods(.ore, 2, 5) * 0.6 + 4
        case .mining: goods(.ore, 2, 5)
        case .trade: Double(villages.count { village in state.works.indices.contains { Int(state.home[$0]) == village.tile && (state.works[$0] == .farm || state.works[$0] == .mine) } }) * flow * 0.9
        case .roads: Double(max(0, villages.count - 1)) * flow * 0.5
        case .couriers: Double(max(state.linked(0).count, (villages.count - 1) / 2)) * flow
        case .riding: 3 + prey * war * 2
        case .archery: 2 + threat * 6 + prey * war * 2
        case .feasts: villages.reduce(0) { $0 + max(0, growthValue($1) - 5) } * min(left, 6)
        case .engines: prey * war * 5
        case .forge: threat * 7 + prey * war * 5
        }
    }

    // MARK: Andar

    /// Quantos passos separam cada casa conhecida das de partida.
    private func travel(from starts: [Int], forRoads: Bool = false) -> [Int] {
        var field = [Int](repeating: 999, count: grid.count), queue = starts, next = 0
        for tile in starts { field[tile] = 0 }
        while next < queue.count {
            let tile = queue[next]
            next += 1
            for other in grid.neighbors[tile] where field[other] == 999 && state.isPassable(other, for: 0) {
                if forRoads && !(state.owner[other] <= 0) { continue }
                field[other] = field[tile] + 1
                queue.append(other)
            }
        }
        return field
    }

    private func march(_ random: inout SeededGenerator) -> NascenteMove? {
        let ready = mine.filter { !$0.hasMoved && !$0.hasStruck }
        guard !ready.isEmpty else { return nil }
        let frontier = left > 1 ? state.terrain.indices.filter { state.isPassable($0, for: 0) && grid.neighbors[$0].contains { !state.seen[0].contains($0) } } : []
        let exploring = travel(from: frontier)
        // Destinos com valor próprio, cada um para uma tropa ou para várias.
        struct Goal { var tile: Int, field: [Int], value: Double, crowd: Int }
        var goals: [Goal] = []
        for tile in state.goods.indices where state.goods[tile] == .spring && left > 2 && state.troop(at: tile) == nil { goals.append(Goal(tile: tile, field: travel(from: [tile]), value: 45, crowd: 1)) }
        for village in state.villages {
            if village.owner == 0 {
                let threat = pressure(on: village)
                if village.isCapital, threat <= 0.3, !enemies.isEmpty, state.troop(at: village.tile) == nil { goals.append(Goal(tile: village.tile, field: travel(from: [village.tile]), value: 14, crowd: 1)) }
                if threat > 0.3 { goals.append(Goal(tile: village.tile, field: travel(from: [village.tile]), value: 20 * min(2, threat) * (village.isCapital ? 2 : 1), crowd: 3)) }
            } else if left > 1 {
                let free = village.owner < 0, conquest = state.options.aim == .conquest
                let value = free ? 50 : (village.isCapital ? (conquest ? 90 : 72) : 48) + Double(village.level) * 3
                goals.append(Goal(tile: village.tile, field: travel(from: [village.tile]), value: value, crowd: free ? 1 : 6))
            }
        }
        var best: NascenteMove?, top = 0.4
        for troop in ready {
            if let village = state.village(at: troop.tile), village.owner != 0 { continue }
            if isNeeded(at: troop.tile) { continue }
            let hurt = troop.health <= 8 && enemies.contains { grid.distance($0.tile, troop.tile) <= 4 }
            let options = state.reach(of: troop)
            let pace = Double(max(2, troop.kind.stats.pace)) / 2
            // Um destino basta: outro mais perto dele fica com o que só leva um.
            let open = goals.filter { goal in
                let mineAway = goal.field[troop.tile]
                return mineAway < 999 && mine.count { $0.tile != troop.tile && goal.field[$0.tile] < mineAway } < goal.crowd
            }
            func appeal(_ tile: Int) -> Double {
                var value = 0.0
                if exploring[tile] < 999 { value = max(value, (troop.kind == .scout ? 22 : 11) / (2 + Double(exploring[tile]) / pace)) }
                for goal in open where goal.field[tile] < 999 {
                    if goal.crowd == 1, troop.kind == .engine { continue }
                    value = max(value, goal.value / (1 + Double(goal.field[tile]) / pace))
                }
                return value
            }
            let caution = hurt ? 1 : 0.35
            func score(_ tile: Int) -> Double {
                (hurt ? 0 : appeal(tile)) - danger(at: tile, for: troop) * caution + (state.owner[tile] == 0 && hurt ? 2 : 0) + (state.terrain[tile] == .field ? 0 : 0.2)
            }
            let stay = score(troop.tile)
            for tile in options {
                let gain = blur(score(tile), &random) - stay
                if gain > top { (best, top) = (.step(from: troop.tile, to: tile), gain) }
            }
        }
        return best
    }
}
