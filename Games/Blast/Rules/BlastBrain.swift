import SuiteCore

/// Um passo do caminho de um computador: a casa e quando dá para entrar nela.
public struct BlastStep: Codable, Equatable, Sendable {
    var cell: Int
    /// O passo da rodada em que a casa fica livre; antes disso, espera do lado de fora.
    var notBefore: Int
    /// A casa é um caixote que vai ser cavado, não um que uma bomba vai abrir.
    var digs: Bool
}

/// O que um computador lembra entre um passo e outro.
public struct BlastMemory: Codable, Equatable, Sendable {
    public var random: SeededGenerator
    /// O que falta andar.
    var path: [BlastStep] = []
    /// A casa para onde ia no último plano, para não ficar trocando de ideia.
    var goal = -1
    /// Em que passo da rodada pensa de novo.
    var nextPlan = 0
    /// Até quando está distraído.
    var restUntil = 0
    /// Quantos passos antes percebe a água nesta rodada: uns ficam para trás e se afogam, e nem toda rodada empata.
    var floodNotice = BlastForecast.never
    /// Resumo das bombas já notadas: se muda, pensa de novo.
    var bombs = 0
    /// A direção de um coice em andamento e até quando insistir nele.
    var push: GridDirection?
    var pushUntil = 0

    /// Passo em que soltou o último pote: quem fica muito tempo sem soltar perde a paciência.
    var lastDrop = 0

    public init(seed: UInt64) { random = SeededGenerator(seed: seed) }
}

/// Os computadores. De tempos em tempos cada um calcula quando cada casa vai pegar fogo, procura as casas seguras
/// aonde dá tempo de chegar e escolhe entre elas. Só solta uma bomba se, com ela, ainda houver para onde ir.
public enum BlastBrain {
    /// O que muda de um nível para o outro.
    struct Skill {
        /// Passos entre um plano e o seguinte.
        var planEvery: Int
        /// Passos até notar uma bomba alheia.
        var reaction: Int
        /// De cada cem planos feitos em lugar seguro, quantos viram distração, e de quantos passos.
        var lapse: Int
        var rest: Int
        /// Sorteio somado à nota de cada casa.
        var noise: Int
        /// Percebe que uma bomba acende a outra.
        var seesChains = true
        /// Quantos passos antes, em média, percebe que uma casa vai alagar.
        var floodNotice = BlastForecast.never
        /// Vontade de chegar perto dos outros.
        var aggression: Int
        /// De cada cem vezes que uma bomba só incomodaria um adversário, em quantas a solta.
        var pressure: Int
        /// Reconhece quando uma bomba aqui deixa alguém sem saída.
        var traps = false
        /// Quantos lugares de armadilha por perto examina a cada plano.
        var ambushes = 0
        /// Solta uma bomba também quando a seguinte fecharia o adversário.
        var squeezes = false
        /// Passos que supõe que a vítima leva para reagir.
        var victimDelay = 0
        /// Evita os lugares em que um adversário o fecharia.
        var isCautious = false
        /// Com bombas acesas, só passa por onde ninguém chega antes para fechar.
        var races = false
        /// Quantos passos antes de a água cobrir tudo passa a arriscar: ficar esperando daria empate.
        var finale = 0
        var kicks = false
        var digs = false
        /// Passos sem soltar pote até soltar um só para mexer o jogo. Sem isto, sem caixotes e sem uma morte certa à
        /// vista, todos ficavam parados esperando a chuva.
        var patience = 0
    }

    static func skill(_ level: ComputerLevel) -> Skill {
        switch level {
        case .iniciante:
            Skill(planEvery: 24, reaction: 45, lapse: 45, rest: 70, noise: 500, seesChains: false,
                  floodNotice: 100, aggression: 5, pressure: 10, patience: 420)
        case .casual:
            Skill(planEvery: 16, reaction: 30, lapse: 18, rest: 45, noise: 250, floodNotice: 200,
                  aggression: 10, pressure: 25, digs: true, patience: 360)
        case .intermediario:
            Skill(planEvery: 11, reaction: 20, lapse: 8, rest: 30, noise: 100, aggression: 6, pressure: 25,
                  traps: true, kicks: true, digs: true, patience: 300)
        case .forte:
            Skill(planEvery: 8, reaction: 12, lapse: 0, rest: 0, noise: 40, aggression: 14, pressure: 5,
                  traps: true, ambushes: 2, victimDelay: 6, isCautious: true, kicks: true, digs: true, patience: 270)
        case .mestre:
            Skill(planEvery: 5, reaction: 5, lapse: 0, rest: 0, noise: 0, aggression: 60, pressure: 0,
                  traps: true, ambushes: 8, squeezes: true, victimDelay: 12, isCautious: true, races: true,
                  finale: 1200, kicks: true, digs: true, patience: 240)
        }
    }

    public static func decide(
        _ sight: BlastSight, me: Int, level: ComputerLevel, memory: inout BlastMemory
    ) -> BlastOrder {
        decide(sight, me: me, skill: skill(level), memory: &memory)
    }

    static func decide(_ sight: BlastSight, me: Int, skill: Skill, memory: inout BlastMemory) -> BlastOrder {
        guard sight.tatus.indices.contains(me), sight.tatus[me].isAlive,
              sight.phase == .playing || sight.phase == .ending else { return BlastOrder() }
        let seen = signature(of: sight, me: me, reaction: skill.reaction)
        if memory.nextPlan == 0 {
            memory.nextPlan = sight.clock + 1 + memory.random.int(below: skill.planEvery)
            memory.bombs = seen
            if skill.floodNotice < BlastForecast.never {
                memory.floodNotice = skill.floodNotice / 3 + memory.random.int(below: skill.floodNotice * 4 / 3)
            }
        }
        let order = steer(sight, me: me, memory: &memory)
        if let order, seen == memory.bombs, sight.clock < memory.nextPlan { return order }
        memory.bombs = seen
        // Cada lugar pensa numa fase própria, para o trabalho não cair todo no mesmo passo.
        let phase = me * skill.planEvery / 4
        memory.nextPlan = sight.clock + skill.planEvery - (sight.clock + phase) % skill.planEvery
        var skill = skill
        skill.floodNotice = memory.floodNotice
        var planner = BlastPlanner(sight, me: me, skill: skill)
        let drops = planner.plan(&memory)
        var result = steer(sight, me: me, memory: &memory) ?? BlastOrder()
        result.drop = drops
        return result
    }

    /// Resumo das bombas que já dá para ter notado.
    private static func signature(of sight: BlastSight, me: Int, reaction: Int) -> Int {
        var result = 1
        for bomb in sight.bombs where isNoticed(bomb, me: me, reaction: reaction) {
            result = (result &* 31 &+ bomb.cell &* 8 &+ (bomb.slide?.rawValue ?? 4)) & 0xFFFF_FFFF
        }
        return result
    }

    static func isNoticed(_ bomb: BlastBomb, me: Int, reaction: Int) -> Bool {
        bomb.owner == me || bomb.timer <= BlastRules.fuse - reaction
    }

    /// Segue o caminho lembrado. `nil` quando ele acabou agora ou não serve mais.
    private static func steer(_ sight: BlastSight, me: Int, memory: inout BlastMemory) -> BlastOrder? {
        let tatu = sight.tatus[me], cell = tatu.cell
        if let push = memory.push {
            if sight.clock < memory.pushUntil, let next = BlastRules.neighbor(of: cell, push),
               sight.bombs.contains(where: { $0.cell == next && $0.slide == nil }) {
                return BlastOrder(push)
            }
            memory.push = nil
            return nil
        }
        guard let first = memory.path.first else { return BlastOrder() }
        if first.cell == cell {
            memory.path.removeFirst()
            if memory.path.isEmpty { return nil }
        }
        let step = memory.path[0]
        guard let direction = GridDirection.allCases.first(where: { BlastRules.neighbor(of: cell, $0) == step.cell })
        else {
            memory.path = []
            return nil
        }
        switch sight.tiles[step.cell] {
        case .rock, .water:
            memory.path = []
            return nil
        case .crate:
            return BlastOrder(step.digs && tatu.claws > 0 ? direction : nil)
        case .floor:
            if sight.bombs.contains(where: { $0.cell == step.cell }) { return BlastOrder() }
        }
        // Só cruza a divisa das casas quando a de lá já apagou.
        let distance = BlastRules.unit / 2 - offset(of: tatu, along: direction)
            + abs(offset(of: tatu, across: direction))
        let entry = sight.clock + (distance + tatu.speed - 1) / tatu.speed - 1
        return BlastOrder(entry < step.notBefore ? nil : direction)
    }

    /// Quanto o tatu já passou do meio da casa, no sentido da direção.
    static func offset(of tatu: BlastTatu, along direction: GridDirection) -> Int {
        let half = BlastRules.unit / 2
        return (tatu.x % BlastRules.unit - half) * direction.columnDelta
            + (tatu.y % BlastRules.unit - half) * direction.rowDelta
    }

    static func offset(of tatu: BlastTatu, across direction: GridDirection) -> Int {
        (direction.columnDelta != 0 ? tatu.y : tatu.x) % BlastRules.unit - BlastRules.unit / 2
    }
}

// MARK: Previsão do fogo

/// Quando cada casa queima ou está fechada, a partir de agora. O tempo vai em fatias de três passos, uma por bit:
/// 192 passos, mais que o pavio e o fogo de uma bomba solta agora.
struct BlastForecast {
    static let slice = 3
    static let never = 1_000_000

    /// Uma bomba, no chão ou deslizando.
    struct Charge {
        var cell: Int
        var timer: Int
        var range: Int
        /// As casas por onde ainda desliza e em quantos passos entra na primeira.
        var track: [Int] = []
        var firstEntry = 0

        func cell(at tick: Int) -> Int {
            guard !track.isEmpty, tick >= firstEntry else { return cell }
            let index = (tick - firstEntry) * BlastRules.slideSpeed / BlastRules.unit
            return track[min(index, track.count - 1)]
        }
    }

    private(set) var lethal: [UInt64]
    private(set) var solid: [UInt64]
    /// Passos até cada casa alagar, com folga.
    let flood: [Int]
    /// O chão como ficará depois de tudo estourar.
    private(set) var tiles: [BlastTile]
    /// Em quantos passos todo o fogo apaga.
    private(set) var quiet = 0

    static func floods(_ sight: BlastSight, notice: Int = never) -> [Int] {
        (0..<BlastRules.size.count).map { cell in
            let ticks = max(0, BlastRules.floodTick(of: cell, options: sight.options) - sight.clock - 3)
            return ticks > notice ? never : ticks
        }
    }

    static let rings: [Int] = (0..<BlastRules.size.count).map(BlastRules.ring)
    /// As quatro vizinhas de cada casa, na ordem das direções; -1 é fora.
    static let neighbors: [Int] = (0..<BlastRules.size.count).flatMap { cell in
        GridDirection.allCases.map { BlastRules.neighbor(of: cell, $0) ?? -1 }
    }

    /// Os bits das fatias que tocam os passos de `first` a `last`.
    static func bits(_ first: Int, _ last: Int) -> UInt64 {
        let low = max(0, first) / slice, high = min(63, last / slice)
        guard last >= 0, low <= high else { return 0 }
        return (UInt64.max >> UInt64(63 - (high - low))) << UInt64(low)
    }

    init(_ sight: BlastSight, _ charges: [Charge], chains: Bool = true, floodNotice: Int = never) {
        let count = BlastRules.size.count
        lethal = Array(repeating: 0, count: count)
        solid = Array(repeating: 0, count: count)
        flood = Self.floods(sight, notice: floodNotice)
        tiles = sight.tiles
        for cell in 0..<count {
            switch tiles[cell] {
            case .floor: break
            case .rock, .crate: solid[cell] = .max
            case .water: lethal[cell] = .max
            }
            if sight.flames[cell] > 0 { lethal[cell] |= Self.bits(0, Int(sight.flames[cell])) }
        }
        var left = charges
        var occupied = [Bool](repeating: false, count: count)
        while let timer = left.min(by: { $0.timer < $1.timer })?.timer {
            let tick = max(0, timer - 1)
            // O que a água já cobriu quando esta estoura.
            for cell in 0..<count where tiles[cell] != .water
            && BlastRules.floodTick(of: cell, options: sight.options) - sight.clock <= tick {
                tiles[cell] = .water
            }
            quiet = tick + BlastRules.flameTicks
            let places = left.map { $0.cell(at: tick) }
            for place in places { occupied[place] = true }
            var queue = left.indices.filter { left[$0].timer == timer }
            var exploded = [Bool](repeating: false, count: left.count)
            for index in queue { exploded[index] = true }
            var burnt: [Int] = []
            while let index = queue.popLast() {
                guard tiles[places[index]] != .water else { continue }
                for cell in BlastRules.blast(
                    from: places[index], range: left[index].range, tiles: tiles, hasBomb: { occupied[$0] }) {
                    lethal[cell] |= Self.bits(tick - 2, tick + BlastRules.flameTicks)
                    if tiles[cell] == .crate { burnt.append(cell) }
                    guard chains, occupied[cell] else { continue }
                    for other in left.indices where places[other] == cell && !exploded[other] {
                        exploded[other] = true
                        queue.append(other)
                    }
                }
            }
            for cell in burnt {
                tiles[cell] = .floor
                solid[cell] = Self.bits(0, tick)
            }
            for place in places { occupied[place] = false }
            for index in left.indices where exploded[index] { block(left[index], until: tick) }
            left = left.indices.filter { !exploded[$0] }.map { left[$0] }
        }
    }

    private mutating func block(_ charge: Charge, until tick: Int) {
        guard !charge.track.isEmpty else {
            solid[charge.cell] |= Self.bits(0, tick)
            return
        }
        solid[charge.cell] |= Self.bits(0, min(tick, charge.firstEntry))
        for (index, cell) in charge.track.enumerated() {
            let entry = charge.firstEntry + index * BlastRules.unit / BlastRules.slideSpeed
            guard entry <= tick else { break }
            let isLast = index == charge.track.count - 1
            solid[cell] |= Self.bits(entry - 3, isLast ? tick : entry + BlastRules.unit / BlastRules.slideSpeed + 3)
        }
    }

    /// Até onde vai uma bomba deslizando, se nada mudar.
    static func charge(_ bomb: BlastBomb, sliding: GridDirection?, in sight: BlastSight) -> Charge {
        var result = Charge(cell: bomb.cell, timer: bomb.timer, range: bomb.range)
        guard let direction = sliding else { return result }
        let middle = BlastRules.center(bomb.cell)
        let passed = (bomb.x - middle.x) * direction.columnDelta + (bomb.y - middle.y) * direction.rowDelta
        result.firstEntry = max(0, (BlastRules.unit / 2 - passed) / BlastRules.slideSpeed)
        var cell = bomb.cell
        while let next = BlastRules.neighbor(of: cell, direction), sight.tiles[next] == .floor,
              !sight.bombs.contains(where: { $0.cell == next }),
              !sight.tatus.contains(where: { $0.isAlive && $0.cell == next }) {
            result.track.append(next)
            cell = next
        }
        return result
    }

    // MARK: Caminhos no tempo

    /// Uma casa num intervalo em que está livre, e o primeiro passo em que dá para estar no meio dela.
    struct Node {
        var cell: Int
        var arrival: Int
        /// Quando o intervalo acaba.
        var until: Int
        /// Quando o intervalo começa: antes disso, não entrar.
        var entry: Int
        var parent: Int
        var direction: Int
        var digs = false
        var hasDug = false
        /// Saiu da fila: a chegada é a melhor possível. Os outros nós não valem.
        var isReached = false
        var next = -1

        /// Dá para ficar: nada queima depois, e a água ainda demora.
        var isHaven: Bool { isReached && until >= 195 && until >= arrival + 60 }
    }

    private func end(of cell: Int, _ slices: Int) -> Int {
        min(slices >= 64 ? Self.never : slices * Self.slice, flood[cell])
    }

    /// As casas aonde dá para chegar vivo, cada uma o mais cedo possível, contando esperas. O primeiro é onde está.
    ///
    /// `slack` alarga o prazo para sair de uma casa. O fogo está previsto ao menos três passos antes de vir, então até
    /// 3 o caminho ainda é seguro; menos que 0 pede folga. Com `ahead`, só entra numa casa antes do passo dado para
    /// ela: é quando um adversário poderia fechá-la.
    func reach(from tatu: BlastTatu, delay: Int = 0, limit: Int = 640, digs: Bool = true, slack: Int = 0,
               ahead: [Int]? = nil) -> [Node] {
        let start = tatu.cell
        let speed = tatu.speed
        let full = (BlastRules.unit + speed - 1) / speed, half = (BlastRules.unit / 2 + speed) / speed
        /// Enquanto o casco protege, o fogo não conta.
        let burns: UInt64 = tatu.invulnerable > 6 ? ~Self.bits(0, tatu.invulnerable - 6) : .max
        var nodes: [Node] = []
        nodes.reserveCapacity(160)
        var heads = [Int](repeating: -1, count: limit)
        /// Por casa, os intervalos já resolvidos, e o último nó criado.
        var closed = [UInt64](repeating: 0, count: BlastRules.size.count)
        var latest = [Int](repeating: -1, count: BlastRules.size.count)
        let startFire = lethal[start] & burns
        let isBurning = startFire & 1 != 0
        nodes.append(Node(
            cell: start, arrival: delay, until: isBurning ? 0 : end(of: start, startFire.trailingZeroBitCount),
            entry: 0, parent: -1, direction: -1))
        guard delay < limit else { return nodes }
        heads[delay] = 0
        var tick = delay
        while tick < limit {
            let index = heads[tick]
            guard index >= 0 else {
                tick += 1
                continue
            }
            let node = nodes[index]
            heads[tick] = node.next
            // A primeira a sair da fila é a que chega mais cedo naquele intervalo.
            let bit: UInt64 = 1 << UInt64(node.entry / Self.slice)
            guard closed[node.cell] & bit == 0 else { continue }
            closed[node.cell] |= bit
            nodes[index].isReached = true
            for side in 0..<4 {
                let next = Self.neighbors[node.cell * 4 + side]
                guard next >= 0 else { continue }
                let fire = lethal[next] & burns
                var time = full, cross = half
                var isCentered = node.direction == side
                if index == 0 {
                    let direction = GridDirection.allCases[side]
                    let along = BlastBrain.offset(of: tatu, along: direction)
                    let across = abs(BlastBrain.offset(of: tatu, across: direction))
                    isCentered = across == 0
                    time = (BlastRules.unit - along + across + speed - 1) / speed
                    cross = max(1, (BlastRules.unit / 2 - along + across + speed) / speed)
                }
                var free = ~(fire | solid[next])
                var digging = false
                // Só cava reto: fora do meio da casa, empurrar o caixote não cava.
                if free == 0, digs, tatu.claws > 0, isCentered, !node.hasDug, solid[next] == .max,
                   tiles[next] == .crate {
                    free = ~fire
                    digging = true
                    time += BlastRules.digTicks + 2
                    cross += BlastRules.digTicks + 2
                }
                while free != 0 {
                    let first = free.trailingZeroBitCount
                    let length = (~(free >> UInt64(first))).trailingZeroBitCount
                    let stop = first + length
                    if stop >= 64 { free = 0 } else { free &= UInt64.max << UInt64(stop) }
                    let leave = max(node.arrival, first * Self.slice - cross)
                    if leave + cross >= node.until + slack, !(isBurning && index == 0 && leave == node.arrival) { break }
                    let arrival = leave + time
                    let until = end(of: next, length >= 64 - first ? 64 : stop)
                    if let ahead, arrival > ahead[next] { break }
                    guard arrival < until, arrival < limit, closed[next] >> UInt64(first) & 1 == 0 else { continue }
                    let last = latest[next]
                    if last >= 0, nodes[last].entry == first * Self.slice, nodes[last].arrival <= arrival { continue }
                    latest[next] = nodes.count
                    nodes.append(Node(
                        cell: next, arrival: arrival, until: until, entry: first * Self.slice, parent: index,
                        direction: side, digs: digging, hasDug: node.hasDug || digging, next: heads[arrival]))
                    heads[arrival] = nodes.count - 1
                }
            }
        }
        return nodes
    }
}

// MARK: Escolhas

/// Um plano de um computador, feito do zero a partir do que ele vê.
struct BlastPlanner {
    private typealias Forecast = BlastForecast

    private let sight: BlastSight
    private let me: Int
    private let tatu: BlastTatu
    private let skill: BlastBrain.Skill
    private var charges: [BlastForecast.Charge]
    /// Quantas bombas ainda pode soltar agora e em quantos passos volta a poder.
    private let bombsLeft: Int
    private let bombWait: Int
    /// Os outros de pé, do mais perto ao mais longe.
    private var rivals: [Int]
    /// O maior alcance entre eles.
    private let rivalRange: Int
    /// O que os outros por perto poderiam soltar já.
    private var threats: [BlastForecast.Charge] = []

    init(_ sight: BlastSight, me: Int, skill: BlastBrain.Skill) {
        self.sight = sight
        self.me = me
        var skill = skill
        if BlastForecast.floods(sight).max() ?? 0 < skill.finale {
            skill.isCautious = false
            skill.races = false
            skill.pressure = 0
        }
        self.skill = skill
        let tatu = sight.tatus[me]
        self.tatu = tatu
        charges = sight.bombs.filter { BlastBrain.isNoticed($0, me: me, reaction: skill.reaction) }
            .map { Forecast.charge($0, sliding: $0.slide, in: sight) }
        let own = sight.bombs.filter { $0.owner == me }
        bombsLeft = tatu.capacity - own.count
        bombWait = bombsLeft > 0 ? 0 : (own.map(\.timer).min() ?? 0)
        // A volta começa em quem vem depois: no empate, o lugar da pessoa não é o preferido.
        let seats = sight.tatus.count
        rivals = (1..<max(seats, 2)).map { (me + $0) % seats }.filter { $0 != me && sight.tatus[$0].isAlive }
        let distances = sight.tatus.map { Self.distance($0.cell, tatu.cell) }
        rivals = rivals.enumerated().sorted { (distances[$0.element], $0.offset) < (distances[$1.element], $1.offset) }
            .map(\.element)
        rivalRange = rivals.map { sight.tatus[$0].range }.max() ?? 0
        guard skill.isCautious else { return }
        for seat in rivals where distances[seat] <= 6 {
            let rival = sight.tatus[seat]
            guard sight.bombs.count(where: { $0.owner == seat }) < rival.capacity,
                  !sight.bombs.contains(where: { $0.cell == rival.cell }) else { continue }
            threats.append(BlastForecast.Charge(cell: rival.cell, timer: BlastRules.fuse, range: rival.range))
        }
    }

    // MARK: Becos

    /// Com bombas acesas, só os caminhos que ninguém chega antes para fechar, se levarem a algum refúgio.
    private mutating func ahead(_ nodes: [BlastForecast.Node], _ forecast: BlastForecast) -> [BlastForecast.Node] {
        let first = forecast.reach(from: tatu, digs: skill.digs, ahead: rivalTimes)
        return first.contains(where: \.isHaven) ? first : nodes
    }

    /// Em quantos passos algum adversário soltaria uma bomba em cada casa.
    private lazy var rivalTimes: [Int] = {
        var result = [Int](repeating: BlastForecast.never, count: BlastRules.size.count)
        guard skill.isCautious else { return result }
        let base = forecast(charges)
        for seat in rivals where Self.distance(sight.tatus[seat].cell, tatu.cell) <= 12 {
            let own = sight.bombs.filter { $0.owner == seat }
            let wait = own.count < sight.tatus[seat].capacity ? 0 : (own.map(\.timer).min() ?? 0)
            for node in base.reach(from: sight.tatus[seat], limit: 200) where node.isReached {
                result[node.cell] = min(result[node.cell], max(node.arrival, wait))
            }
        }
        return result
    }()

    /// Em quantos passos um adversário conseguiria fechar com uma bomba quem estiver parado em `home`.
    private func exposure(of home: Int, in forecast: BlastForecast, times: [Int], range: Int) -> Int {
        var soonest = BlastForecast.never
        for side in 0..<4 {
            var cell = home
            for _ in 0..<range {
                cell = BlastForecast.neighbors[cell * 4 + side]
                guard cell >= 0, forecast.tiles[cell] == .floor, forecast.solid[cell] & 1 == 0 else { break }
                let time = times[cell]
                guard time < soonest else { continue }
                // Uma bomba que chega tarde encontra as de agora já apagadas.
                let isLate = time + BlastRules.fuse > forecast.quiet + 45
                if seals(cell, home, forecast, range: range, isQuiet: isLate) { soonest = time }
            }
        }
        return soonest
    }

    /// Há um refúgio aonde se chega antes dos adversários e que nenhum deles tem tempo de trancar.
    private func isSecure(
        _ tatu: BlastTatu, in forecast: BlastForecast, delay: Int = 0, times: [Int], range: Int
    ) -> Bool {
        var checked = 0
        for node in forecast.reach(from: tatu, delay: delay, limit: 200, ahead: times) where node.isHaven {
            if exposure(of: node.cell, in: forecast, times: times, range: range) > node.arrival + 90 { return true }
            checked += 1
            if checked >= 12 { break }
        }
        return false
    }

    /// Com uma bomba em `plug`, tudo aonde dá para ir a partir de `home` queima.
    private func seals(_ plug: Int, _ home: Int, _ forecast: BlastForecast, range: Int, isQuiet: Bool) -> Bool {
        let fire = BlastRules.blast(from: plug, range: range, tiles: forecast.tiles) { _ in false }
        var seen = [home], head = 0
        while head < seen.count {
            let cell = seen[head]
            head += 1
            if !fire.contains(cell), isQuiet || forecast.lethal[cell] == 0 { return false }
            for side in 0..<4 {
                let next = BlastForecast.neighbors[cell * 4 + side]
                guard next >= 0, next != plug, forecast.tiles[next] == .floor,
                      isQuiet || forecast.solid[next] & 1 == 0, !seen.contains(next) else { continue }
                seen.append(next)
            }
        }
        return true
    }

    static func distance(_ a: Int, _ b: Int) -> Int {
        let columns = BlastRules.size.columns
        return abs(a / columns - b / columns) + abs(a % columns - b % columns)
    }

    /// Escreve o caminho na memória. Verdadeiro se é para soltar uma bomba agora.
    mutating func plan(_ memory: inout BlastMemory) -> Bool {
        let base = forecast(charges)
        var nodes = base.reach(from: tatu, digs: skill.digs)
        if !nodes.contains(where: \.isHaven) { nodes = base.reach(from: tatu, digs: skill.digs, slack: 3) }
        guard nodes.contains(where: \.isHaven) else {
            // Sem saída: tenta empurrar a bomba que fecha o caminho; senão, vai aonde dura mais.
            if skill.kicks, let direction = kick(when: { charges in
                forecast(charges).reach(from: tatu, limit: 200).contains(where: \.isHaven)
            }) {
                push(direction, &memory)
                return false
            }
            let best = nodes.indices.filter { nodes[$0].isReached }
                .max { (nodes[$0].until, -nodes[$0].arrival) < (nodes[$1].until, -nodes[$1].arrival) }
            follow(best ?? 0, nodes, &memory)
            return false
        }
        if skill.lapse > 0, nodes[0].isHaven {
            if sight.clock < memory.restUntil { return false }
            if memory.random.int(below: 100) < skill.lapse {
                memory.restUntil = sight.clock + skill.rest / 2 + memory.random.int(below: skill.rest)
                memory.path = []
                return false
            }
        }
        let canDrop = bombsLeft > 0 && sight.phase == .playing && sight.tiles[tatu.cell] == .floor
            && !sight.bombs.contains { $0.cell == tatu.cell }
        // Quem já não tem saída não precisa de outra bomba.
        let victims = !skill.traps || sight.phase != .playing ? [] : rivals.filter {
            Self.distance(sight.tatus[$0].cell, tatu.cell) <= 8 && hasEscape($0, in: base)
        }
        if canDrop, wantsToAttack(victims, &memory), let after = escape(droppingAt: tatu.cell, tatu) {
            memory.lastDrop = sight.clock
            leave(after.forecast, after.nodes, &memory)
            return true
        }
        // Impaciente, solta um pote se alguém está por perto e há saída, mesmo sem a folga que os cautelosos pedem.
        let isRestless = skill.patience > 0 && sight.clock - memory.lastDrop > skill.patience + me * 30
        if canDrop, isRestless, bombsLeft == tatu.capacity,
           rivals.contains(where: { Self.distance(sight.tatus[$0].cell, tatu.cell) <= tatu.range + 2 }),
           let after = escape(droppingAt: tatu.cell, tatu, isBold: true) {
            memory.lastDrop = sight.clock
            leave(after.forecast, after.nodes, &memory)
            return true
        }
        if skill.kicks, !victims.isEmpty, let direction = kick(when: { charges in
            let after = forecast(charges)
            return victims.contains { !hasEscape($0, in: after) }
                && after.reach(from: tatu, limit: 200).contains(where: \.isHaven)
        }) {
            push(direction, &memory)
            return false
        }
        if bombWait <= 60, let spot = ambush(victims, nodes) {
            follow(spot, nodes, &memory)
            return false
        }
        if skill.races, base.quiet > 0 {
            nodes = ahead(nodes, base)
        }
        let (choice, isSpot) = choose(nodes, base, bombsLeft: bombsLeft, &memory)
        if canDrop, isSpot, nodes[choice].cell == tatu.cell,
           let after = escape(droppingAt: tatu.cell, tatu) {
            memory.lastDrop = sight.clock
            leave(after.forecast, after.nodes, &memory)
            return true
        }
        follow(choice, nodes, &memory)
        return false
    }

    /// Acaba de soltar uma bomba onde está: já sai para o próximo lugar.
    private mutating func leave(_ after: BlastForecast, _ nodes: [BlastForecast.Node], _ memory: inout BlastMemory) {
        charges.append(BlastForecast.Charge(cell: tatu.cell, timer: BlastRules.fuse, range: tatu.range))
        let nodes = skill.races ? ahead(nodes, after) : nodes
        let (choice, _) = choose(nodes, after, bombsLeft: bombsLeft - 1, &memory)
        follow(choice, nodes, &memory)
    }

    private func forecast(_ charges: [BlastForecast.Charge]) -> BlastForecast {
        BlastForecast(sight, charges, chains: skill.seesChains, floodNotice: skill.floodNotice)
    }

    private func follow(_ target: Int, _ nodes: [BlastForecast.Node], _ memory: inout BlastMemory) {
        memory.push = nil
        memory.goal = nodes[target].cell
        memory.path = []
        var index = target
        while index > 0 {
            let node = nodes[index]
            memory.path.append(BlastStep(
                cell: node.cell, notBefore: node.entry > 0 ? sight.clock + node.entry : 0, digs: node.digs))
            index = node.parent
        }
        memory.path.reverse()
    }

    // MARK: Ataque

    private func hasEscape(_ seat: Int, in forecast: BlastForecast) -> Bool {
        forecast.reach(from: sight.tatus[seat], delay: skill.victimDelay, limit: 200).contains(where: \.isHaven)
    }

    /// Uma bomba aqui fecha alguém, ou ao menos o obriga a correr.
    private func wantsToAttack(_ victims: [Int], _ memory: inout BlastMemory) -> Bool {
        guard bombsLeft > 0 else { return false }
        let bomb = BlastForecast.Charge(cell: tatu.cell, timer: BlastRules.fuse, range: tatu.range)
        if !victims.isEmpty {
            let after = forecast(charges + [bomb])
            if victims.contains(where: { !hasEscape($0, in: after) }) { return true }
            if skill.squeezes, bombsLeft > 1 {
                var times = [Int](repeating: BlastForecast.never, count: BlastRules.size.count)
                for node in after.reach(from: tatu, limit: 200) where node.isReached {
                    times[node.cell] = min(times[node.cell], node.arrival)
                }
                if victims.contains(where: { seat in
                    !isSecure(sight.tatus[seat], in: after, delay: skill.victimDelay, times: times, range: tatu.range)
                }) { return true }
            }
        }
        guard skill.pressure > 0,
              rivals.contains(where: { Self.distance(sight.tatus[$0].cell, tatu.cell) <= tatu.range + 1 }) else { return false }
        let fire = BlastRules.blast(from: tatu.cell, range: tatu.range, tiles: sight.tiles) { cell in
            sight.bombs.contains { $0.cell == cell }
        }
        let isClose = rivals.contains { fire.contains(sight.tatus[$0].cell) }
        return isClose && memory.random.int(below: 100) < skill.pressure
    }

    /// O que sobra depois de soltar uma bomba numa casa, se houver para onde ir. Os cautelosos também contam com as
    /// bombas que os outros por perto poderiam soltar em seguida.
    private mutating func escape(
        droppingAt cell: Int, _ tatu: BlastTatu, isBold: Bool = false
    ) -> (forecast: BlastForecast, nodes: [BlastForecast.Node])? {
        let bomb = BlastForecast.Charge(cell: cell, timer: BlastRules.fuse, range: tatu.range)
        let after = forecast(charges + [bomb])
        let nodes = after.reach(from: tatu, digs: skill.digs, slack: -4)
        guard nodes.contains(where: \.isHaven) else { return nil }
        let others = threats.filter { $0.cell != cell }
        if !others.isEmpty {
            let worst = forecast(charges + [bomb] + others)
            guard worst.reach(from: tatu, limit: 200).contains(where: \.isHaven) else { return nil }
        }
        if skill.isCautious, !isBold, !rivals.isEmpty {
            guard isSecure(tatu, in: after, times: rivalTimes, range: rivalRange) else { return nil }
        }
        return (after, nodes)
    }

    /// Uma casa por perto de onde uma bomba deixaria alguém sem saída.
    private mutating func ambush(_ victims: [Int], _ nodes: [BlastForecast.Node]) -> Int? {
        guard skill.ambushes > 0, let victim = victims.first else { return nil }
        let place = sight.tatus[victim].cell
        var spots: [(cost: Int, index: Int)] = []
        for (index, node) in nodes.enumerated()
        where node.isHaven && index > 0 && node.arrival <= 80 && node.arrival >= bombWait {
            let distance = Self.distance(node.cell, place)
            guard distance <= 4, !sight.bombs.contains(where: { $0.cell == node.cell }) else { continue }
            spots.append((distance * 15 + node.arrival, index))
        }
        spots.sort { ($0.cost, $0.index) < ($1.cost, $1.index) }
        for (_, index) in spots.prefix(skill.ambushes) {
            let cell = nodes[index].cell
            let bomb = BlastForecast.Charge(cell: cell, timer: BlastRules.fuse, range: tatu.range)
            guard !hasEscape(victim, in: forecast(charges + [bomb])),
                  escape(droppingAt: cell, moved(to: cell)) != nil else { continue }
            return index
        }
        return nil
    }

    private func moved(to cell: Int) -> BlastTatu {
        var result = tatu
        (result.x, result.y) = BlastRules.center(cell)
        return result
    }

    /// Uma direção em que há uma bomba encostada que pode deslizar e, deslizando, dá o resultado pedido.
    private func kick(when isGood: ([BlastForecast.Charge]) -> Bool) -> GridDirection? {
        guard tatu.kick else { return nil }
        for direction in GridDirection.allCases {
            // Fora do meio da casa, andar contra a bomba não a empurra.
            guard BlastBrain.offset(of: tatu, across: direction) == 0,
                  let next = BlastRules.neighbor(of: tatu.cell, direction),
                  let index = sight.bombs.firstIndex(where: { $0.cell == next && $0.slide == nil }),
                  BlastBrain.isNoticed(sight.bombs[index], me: me, reaction: skill.reaction) else { continue }
            let moved = BlastForecast.charge(sight.bombs[index], sliding: direction, in: sight)
            guard !moved.track.isEmpty else { continue }
            if isGood(charges.filter { $0.cell != next } + [moved]) { return direction }
        }
        return nil
    }

    private func push(_ direction: GridDirection, _ memory: inout BlastMemory) {
        memory.path = []
        memory.push = direction
        memory.pushUntil = sight.clock + 24
    }

    // MARK: Aonde ir

    /// O que vale um reforço para mim.
    private func value(_ item: BlastItem) -> Int {
        switch item {
        case .powder: tatu.range < 7 ? 60 : 0
        case .satchel: tatu.capacity < 6 ? 70 : 0
        case .sandals: tatu.sandals < 3 ? 80 : 0
        case .kick: tatu.kick ? 0 : 45
        case .shell: tatu.shell ? 0 : 100
        case .claw: tatu.claws < 6 ? 35 : 0
        }
    }

    /// O que uma bomba na casa abriria: caixotes que nenhuma outra vai derrubar, menos os reforços que queimaria.
    private func harvest(at origin: Int, _ forecast: BlastForecast, _ centerBonus: Int) -> Int {
        var crates = 0, extra = 0
        for side in 0..<4 {
            var cell = origin
            for _ in 0..<tatu.range {
                cell = BlastForecast.neighbors[cell * 4 + side]
                guard cell >= 0, forecast.tiles[cell] == .floor || forecast.tiles[cell] == .crate else { break }
                if forecast.tiles[cell] == .crate {
                    crates += 1
                    extra += BlastForecast.rings[cell] * centerBonus
                    break
                }
                if let item = sight.items[cell] { extra -= value(item) / 2 }
            }
        }
        return crates == 0 ? 0 : max(0, crates * (34 - crates * 3) + extra)
    }

    /// A melhor casa segura, e se a graça dela é soltar uma bomba ali.
    private mutating func choose(
        _ nodes: [BlastForecast.Node], _ forecast: BlastForecast, bombsLeft: Int, _ memory: inout BlastMemory
    ) -> (index: Int, isSpot: Bool) {
        let wait = bombsLeft > 0 ? 0 : max(1, bombWait > 0 ? bombWait : BlastRules.fuse)
        let untilFlood = forecast.flood[0]
        let hurry = max(0, min(100, (1500 - untilFlood) / 10))
        let salt = skill.noise > 0 ? memory.random.int(below: 1 << 30) : 0
        let prey = rivals.first.map { sight.tatus[$0].cell }
        /// Onde continuaria seguro mesmo se os outros por perto soltassem bombas agora.
        var isSafe: [Bool]?
        if !threats.isEmpty {
            var safe = [Bool](repeating: false, count: BlastRules.size.count)
            for node in self.forecast(charges + threats).reach(from: tatu, limit: 200) where node.isHaven {
                safe[node.cell] = true
            }
            if safe.contains(true) { isSafe = safe }
        }
        var best = -1, bestScore = Int.min, bestIsSpot = false
        var options: [(score: Int, spot: Int, index: Int, isChecked: Bool)] = []
        var isKnown = [Bool](repeating: false, count: BlastRules.size.count)
        for (index, node) in nodes.enumerated() where node.isHaven && !isKnown[node.cell] {
            let cell = node.cell
            isKnown[cell] = true
            var score = -node.arrival / 8
            if let item = sight.items[cell] {
                var worth = value(item)
                if rivals.contains(where: { Self.distance(sight.tatus[$0].cell, cell) * 20 < node.arrival }) {
                    worth /= 2
                }
                score += worth * 1000 / (node.arrival + 50)
            }
            if let prey { score -= skill.aggression * Self.distance(cell, prey) }
            score += hurry * BlastForecast.rings[cell] * 3
            if let isSafe, !isSafe[cell] { score -= 600 }
            if skill.noise > 0 {
                score += Int((UInt64(salt + cell) &* 0x9E37_79B9_7F4A_7C15) >> 40) % skill.noise
            }
            if cell == memory.goal { score += 60 }
            var spot = 0
            if sight.phase == .playing {
                spot = harvest(at: cell, forecast, hurry / 10) * 1000 / (max(node.arrival, wait) + 50)
            }
            options.append((score, spot, index, !skill.isCautious))
        }
        // As mais promissoras primeiro: a bomba só conta se de lá der para escapar dela, e os becos em que alguém
        // chegaria a tempo de fechar a saída perdem pontos.
        for _ in 0..<12 {
            best = -1
            bestScore = .min
            for (offset, option) in options.enumerated() where option.score + option.spot > bestScore {
                (best, bestScore) = (offset, option.score + option.spot)
            }
            guard best >= 0 else { break }
            let node = nodes[options[best].index], cell = node.cell
            if !options[best].isChecked {
                options[best].isChecked = true
                let time = exposure(of: cell, in: forecast, times: rivalTimes, range: rivalRange)
                let penalty = max(0, 150 + node.arrival - time) * 4
                options[best].score -= penalty
                if penalty > 0 { continue }
            }
            guard options[best].spot > 0 else { break }
            let start = cell == tatu.cell ? tatu : moved(to: cell)
            if escape(droppingAt: cell, start) != nil {
                bestIsSpot = true
                break
            }
            options[best].spot = 0
        }
        guard best >= 0 else { return (0, false) }
        return (options[best].index, bestIsSpot)
    }
}
