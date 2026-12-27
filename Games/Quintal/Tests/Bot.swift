import DefenseKit
import Foundation
import SuiteCore
@testable import QuintalRules

/// Jogadores automáticos, para medir o equilíbrio sem tela.
struct Bot {
    enum Style: Equatable {
        /// Põe torres quaisquer ao lado de onde os bichos passam, e melhora uma de vez em quando.
        case naive
        /// Alonga o caminho e escolhe torres para o que vem.
        case sensible
        /// Alonga o caminho, mas só com um tipo de torre depois do estilingue.
        case only(TowerKind)
        /// Constrói bem, mas sem pensar no caminho.
        case noMaze
    }

    /// O que um jogador experiente ajusta no próprio plano.
    struct Plan: Equatable {
        /// Compra arrudas onde elas fortalecem torres boas.
        var usesHerbs = false
        /// Quantas ondas à frente ele prepara.
        var horizon = 4
        /// Moedas gastas em força para cada muro a mais.
        var goldPerWall = 14.0
        var maxWalls = 75
        /// Quanto teme quem voa e os chefes, além da conta.
        var airFear = 1.0
        var bossFear = 1.0
        /// Só compra o que rende ao menos esta fração da melhor oferta; senão, poupa.
        var patience = 0.6

        /// Pensa sete ondas à frente e não exagera contra quem voa.
        static let expert = Plan(usesHerbs: true, horizon: 7, airFear: 0.6)
    }

    let style: Style
    var plan = Plan()
    var random: SeededGenerator

    static func play(
        _ options: QuintalOptions, _ style: Style, seed: UInt64, scale: Double? = nil, maxWave: Int = 200, plan: Plan = Plan(),
        watch: (QuintalState) -> Void = { _ in }
    ) -> QuintalState {
        var state = QuintalRules.newGame(options: options, seed: seed)
        if let scale { state.healthScale = scale }
        var bot = Bot(style: style, plan: plan, random: SeededGenerator(seed: seed ^ 0xB07))
        while !QuintalRules.status(of: state).isFinished, state.wave <= maxWave {
            if state.tick.isMultiple(of: 60) { bot.act(&state) }
            QuintalRules.tick(&state)
            watch(state)
        }
        return state
    }

    mutating func act(_ state: inout QuintalState) {
        switch style {
        case .naive:
            if random.chance(1, in: 3) {
                if random.chance(1, in: 3), let tower = random.element(of: state.towers) {
                    _ = QuintalRules.apply(.upgrade(tower.id), to: &state)
                } else {
                    let crossings = state.options.difficulty.crossings
                    guard let crossing = random.element(of: crossings), let door = state.field.bestEntrance(crossing),
                          let cell = random.element(of: state.field.route(from: door, toward: crossing)) else { return }
                    let corner = GridPoint(cell / Field.columns + random.int(below: 5) - 3, cell % Field.columns + random.int(below: 5) - 3)
                    let kind = random.chance(1, in: 3) ? .slingshot : TowerKind.allCases[random.int(below: 6)]
                    _ = QuintalRules.apply(.build(kind, corner), to: &state)
                }
            }
        case .sensible, .only, .noMaze:
            for _ in 0..<6 where !improve(&state) { break }
        }
        if state.wave == 0 { _ = QuintalRules.apply(.callWave, to: &state) }
    }

    private func length(_ field: Field, _ crossings: [Field.Crossing]) -> Double {
        crossings.reduce(0) { sum, crossing in
            sum + Double(field.bestEntrance(crossing).map { field.remaining[crossing.rawValue][$0] } ?? 0) / 10
        }
    }

    /// Uma compra: mais muro enquanto é barato, depois força contra as próximas ondas.
    private mutating func improve(_ state: inout QuintalState) -> Bool {
        let walls = state.towers.count
        // Um muro para cada tanto de moedas já gastas em força.
        let spent = state.towers.reduce(0) { $0 + $1.spent }
        let wantsWall = walls < 8 || Double(walls) * plan.goldPerWall < Double(spent)
        if wantsWall, walls < plan.maxWalls, state.gold >= 5 {
            if let corner = bestCorner(state) { return QuintalRules.apply(.build(.slingshot, corner), to: &state) }
        }
        return strengthen(&state)
    }

    private mutating func bestCorner(_ state: QuintalState) -> GridPoint? {
        if style == .noMaze { return beside(state) }
        let crossings = state.options.difficulty.crossings
        let open = Maze.plan(state.options.yard, crossings).filter { corner in
            Field.footprint(corner)!.allSatisfy(state.field.isFree) && state.refusal(.slingshot, at: corner) == nil
        }
        // Nenhum lado fica sem torres: primeiro cobre os dois caminhos.
        for crossing in crossings {
            guard let door = state.field.bestEntrance(crossing) else { continue }
            let route = state.field.route(from: door, toward: crossing).map(Field.center)
            func cover(_ center: Place) -> Int { route.count { $0.distance(to: center) < 3 } }
            guard state.towers.count(where: { cover($0.center) > 2 }) < 5 else { continue }
            if let best = open.max(by: { cover($0.middle) < cover($1.middle) }) { return best }
        }
        // O plano já vem na ordem em que cada torre mais alonga o caminho.
        return open.first
    }

    /// Um lugar junto do caminho que não o alonga.
    private func beside(_ state: QuintalState) -> GridPoint? {
        let crossings = state.options.difficulty.crossings
        let base = length(state.field, crossings)
        var best: (corner: GridPoint, score: Double)?
        for row in 3..<14 {
            for column in 3..<20 {
                let corner = GridPoint(row, column)
                guard let cells = Field.footprint(corner), cells.allSatisfy(state.field.isFree) else { continue }
                var next = state.field
                next.occupy(cells, with: 0)
                let score = -Place(Double(column) + 1, Double(row) + 1).distance(to: Place(12, 9)) - (length(next, crossings) - base) * 4
                if best == nil || score > best!.score, state.refusal(.slingshot, at: corner) == nil { best = (corner, score) }
            }
        }
        return best?.corner
    }

    /// Melhora ou acrescenta a torre que mais rende contra as próximas ondas.
    private func strengthen(_ state: inout QuintalState) -> Bool {
        let crossings = state.options.difficulty.crossings
        var demand: [CritterKind: Double] = [:]
        // Quanto dano cada tipo vai exigir na pior das próximas ondas.
        for wave in max(1, state.wave)...(state.wave + plan.horizon) {
            var need: [CritterKind: Double] = [:]
            for group in Waves.groups(wave, crossings: crossings.count) {
                let stats = group.kind.stats
                need[group.kind, default: 0] += Waves.health(wave) * stats.health * Double(group.count) * stats.speed
                    * (stats.isFlying ? plan.airFear : group.kind == .beetle ? plan.bossFear : 1)
            }
            for (kind, value) in need { demand[kind] = max(demand[kind] ?? 0, value) }
        }
        var path: [Place] = []
        for crossing in crossings {
            if let door = state.field.bestEntrance(crossing) { path += state.field.route(from: door, toward: crossing).map(Field.center) }
        }
        // Quem voa segue reto da porta à saída: conta quanto dessas linhas cada torre alcança, na média das portas.
        let lanes = crossings.flatMap { crossing in
            Field.entrance(crossing).map { door in
                let start = Field.center(door)
                return crossing == .across ? (0..<Field.columns).map { Place(Double($0) + 0.5, start.y) } : (0..<Field.rows).map { Place(start.x, Double($0) + 0.5) }
            }
        }
        let doors = Double(lanes.count) / Double(crossings.count)
        let kinds = CritterKind.allCases.filter { demand[$0] != nil }
        func supply(_ kind: TowerKind, _ level: Int, _ center: Place) -> [Double] {
            let stats = kind.stats(level: level)
            let cover = Double(path.count { $0.distance(to: center) < stats.range })
            let overhead = Double(lanes.reduce(0) { $0 + $1.count { $0.distance(to: center) < stats.range } }) / doors
            return kinds.map { critter in
                let foe = critter.stats
                guard foe.isFlying ? stats.hitsAir : stats.hitsGround else { return 0 }
                let crowd = kind == .racket ? 0.7 : stats.splash > 0 || kind == .slipper ? (critter == .termite ? 4 : critter == .beetle ? 1 : 1.8) : 1
                let cold = kind == .popsicle && !foe.resistsCold ? 2.5 : 1
                let reach = foe.isFlying ? overhead : cover
                return stats.damagePerSecond * foe.defenses.passing(stats.kind) * crowd * cold * reach
            }
        }
        var total = Array(repeating: 40.0, count: kinds.count)
        // Sem o reforço das arrudas, e com ele.
        let plain = state.towers.map { supply($0.kind, $0.level, $0.center) }
        let current = zip(state.towers, plain).map { tower, line in line.map { $0 * (1 + tower.boost) } }
        for line in current { for index in kinds.indices { total[index] += line[index] } }
        func gain(_ new: [Double], _ old: [Double]?) -> Double {
            // Vale mais reforçar onde a defesa está mais curta.
            kinds.indices.reduce(0) { sum, index in
                let before = demand[kinds[index]]! / total[index]
                let after = demand[kinds[index]]! / max(1, total[index] + new[index] - (old?[index] ?? 0))
                return sum + before * before - after * after
            }
        }
        /// O que as vizinhas de uma arruda ganham com ela.
        func helped(by herb: Tower, _ boost: Double) -> [Double] {
            var sum = Array(repeating: 0.0, count: kinds.count)
            for (index, other) in state.towers.enumerated() where other.kind != .herb && other.id != herb.id && herb.touches(other) {
                for column in kinds.indices { sum[column] += plain[index][column] * boost }
            }
            return sum
        }
        var offers: [(input: QuintalInput, price: Int, score: Double)] = []
        for (index, tower) in state.towers.enumerated() {
            if case .only(let kind) = style, tower.kind != kind { continue }
            if let price = tower.upgradePrice, tower.kind == .herb {
                let extra = TowerKind.herb.stats(level: tower.level + 1).boost - tower.stats.boost
                offers.append((.upgrade(tower.id), price, gain(helped(by: tower, extra), nil) / Double(price)))
            } else if let price = tower.upgradePrice {
                offers.append((.upgrade(tower.id), price, gain(supply(tower.kind, tower.level + 1, tower.center).map { $0 * (1 + tower.boost) }, current[index]) / Double(price)))
            }
        }
        let allowed: [TowerKind] = if case .only(let kind) = style { [kind] } else { TowerKind.allCases.filter { $0 != .herb && $0 != .slingshot } }
        // Trocar um estilingue simples por uma torre melhor não mexe no labirinto.
        for tower in state.towers where tower.kind == .slingshot && tower.level == 1 && (path + lanes.joined()).contains(where: { $0.distance(to: tower.center) < 2.2 }) {
            for kind in allowed where kind != .slingshot {
                offers.append((.sell(tower.id), kind.price, gain(supply(kind, 1, tower.center), nil) / Double(kind.price)))
            }
        }
        if plan.usesHerbs {
            for tower in state.towers where tower.kind == .slingshot && tower.level == 1 {
                let score = gain(helped(by: tower, TowerKind.herb.stats(level: 1).boost), nil) / Double(TowerKind.herb.price)
                offers.append((.sell(-tower.id), TowerKind.herb.price, score))
            }
        }
        guard let top = offers.map(\.score).max(),
              let best = offers.filter({ $0.price <= state.gold && $0.score >= top * plan.patience }).max(by: { $0.score < $1.score })
        else { return false }
        if case .sell(let id) = best.input, id < 0, let tower = state.tower(-id) {
            _ = QuintalRules.apply(.sell(tower.id), to: &state)
            return QuintalRules.apply(.build(.herb, tower.corner), to: &state)
        }
        guard case .sell(let id) = best.input, let tower = state.tower(id) else { return QuintalRules.apply(best.input, to: &state) }
        let kind = allowed.filter { $0.price <= state.gold }
            .max { gain(supply($0, 1, tower.center), nil) / Double($0.price) < gain(supply($1, 1, tower.center), nil) / Double($1.price) }!
        _ = QuintalRules.apply(best.input, to: &state)
        return QuintalRules.apply(.build(kind, tower.corner), to: &state)
    }
}

private extension GridPoint {
    /// O meio de uma torre com o canto aqui.
    var middle: Place { Place(Double(column) + 1, Double(row) + 1) }
}

/// Labirintos planejados por tentativa: começa de paredes em zigue-zague e troca torres enquanto o caminho cresce.
enum Maze {
    private static let plans: [String: [GridPoint]] = {
        var result: [String: [GridPoint]] = [:]
        for yard in Yard.allCases {
            for crossings in [[Field.Crossing.across], [.across, .down]] { result[key(yard, crossings)] = search(yard, crossings) }
        }
        return result
    }()

    private static func key(_ yard: Yard, _ crossings: [Field.Crossing]) -> String { "\(yard)\(crossings.count)" }
    static func plan(_ yard: Yard, _ crossings: [Field.Crossing]) -> [GridPoint] { plans[key(yard, crossings)]! }

    /// Tamanho do caminho com o plano completo, para conferir.
    static func lengths(_ yard: Yard) -> [Int] {
        [[Field.Crossing.across], [.across, .down]].flatMap { crossings in
            var field = Field(obstacles: yard.obstacles)
            for corner in plan(yard, crossings) { field.occupy(Field.footprint(corner)!, with: 0) }
            return crossings.map { field.remaining[$0.rawValue][field.bestEntrance($0)!] / 10 }
        }
    }

    private static func search(_ yard: Yard, _ crossings: [Field.Crossing]) -> [GridPoint] {
        var random = SeededGenerator(seed: 11)
        let empty = Field(obstacles: yard.obstacles)
        func field(_ corners: Set<GridPoint>) -> Field? {
            var result = empty
            for corner in corners {
                guard let cells = Field.footprint(corner), cells.allSatisfy({ result.isFree($0) && !Field.gates.contains($0) }) else { return nil }
                result.fill(cells)
            }
            result.occupy([], with: 0)
            return result
        }
        func value(_ corners: Set<GridPoint>) -> Double? {
            guard let field = field(corners) else { return nil }
            var sum = 0.0
            for crossing in Field.Crossing.allCases {
                guard let door = field.bestEntrance(crossing) else { return nil }
                if crossings.contains(crossing) { sum += 50 * log(Double(field.remaining[crossing.rawValue][door]) / 10) }
            }
            return sum - Double(corners.count) * 0.1
        }
        var current: Set<GridPoint> = []
        for (index, column) in stride(from: 2, to: 21, by: 3).enumerated() {
            for row in stride(from: index.isMultiple(of: 2) ? 0 : 2, to: index.isMultiple(of: 2) ? 16 : 18, by: 2) {
                let new = current.union([GridPoint(row, column)])
                if value(new) != nil { current = new }
            }
        }
        var score = value(current)!
        var best = (current, score)
        let rounds = 15_000
        for round in 0..<rounds {
            var next = current
            guard let old = random.element(of: next.sorted()) else { break }
            switch random.int(below: 3) {
            case 0: next.insert(GridPoint(random.int(below: 17), random.int(below: 23)))
            case 1: next.remove(old)
            default:
                next.remove(old)
                next.insert(GridPoint(old.row + random.int(below: 3) - 1, old.column + random.int(below: 3) - 1))
            }
            guard next.count <= 72, let new = value(next) else { continue }
            let heat = 0.8 * (1 - Double(round) / Double(rounds)) + 0.05
            if new > score || random.int(below: 1000) < Int(1000 * exp((new - score) / heat)) { (current, score) = (next, new) }
            if score > best.1 { best = (current, score) }
        }
        // Tira uma torre por vez, sempre a que menos encurta o caminho. Ao contrário, essa é a ordem de erguer.
        var rest = best.0
        var order: [GridPoint] = []
        while !rest.isEmpty {
            let next = rest.sorted().max { (value(rest.subtracting([$0])) ?? 0) < (value(rest.subtracting([$1])) ?? 0) }!
            rest.remove(next)
            order.append(next)
        }
        return order.reversed()
    }
}
