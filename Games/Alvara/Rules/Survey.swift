/// Por que um lote não cresce, ou por que está perdendo gente.
public enum Reason: Equatable, Sendable {
    case noRoad, noPower, noWater
    /// O valor do terreno está abaixo do pedido.
    case lowValue(needs: Int)
    case polluted
    case jammed
    case noSchool, noClinic
    case fewCustomers(needs: Int)
    case noAvenue
    case noDemand
}

/// Tudo o que se calcula do estado de um dia: redes, poluição, valor do terreno, trânsito e procura.
///
/// Depende só do que está construído. Por isso não vai para o arquivo salvo, e a explicação que o jogador lê
/// nunca discorda do que a simulação faz.
public struct Survey: Equatable, Sendable {
    /// A rua que atende cada casa, ou -1.
    public internal(set) var access = Array(repeating: -1, count: Land.count)
    public internal(set) var hasPower = Array(repeating: false, count: Land.count)
    public internal(set) var hasWater = Array(repeating: false, count: Land.count)
    public internal(set) var pollution = Array(repeating: 0, count: Land.count)
    public internal(set) var value = Array(repeating: 0, count: Land.count)
    public internal(set) var hasSchool = Array(repeating: false, count: Land.count)
    public internal(set) var hasClinic = Array(repeating: false, count: Land.count)
    public internal(set) var customers = Array(repeating: 0, count: Land.count)
    /// Pessoas que passam por cada rua a caminho do trabalho, em porcentagem do que ela aguenta.
    public internal(set) var traffic = Array(repeating: 0, count: Land.count)

    public internal(set) var population = 0
    public internal(set) var shopJobs = 0
    public internal(set) var workJobs = 0
    public internal(set) var power = Supply()
    public internal(set) var water = Supply()
    /// Média do valor do terreno onde há moradores.
    public internal(set) var comfort = 50
    /// Quanto a cidade atrai gente, em porcentagem.
    public internal(set) var appeal = 0
    /// Quanto falta, ou sobra, de moradia, comércio e oficinas.
    public internal(set) var homesWanted = 0
    public internal(set) var shopsWanted = 0
    public internal(set) var worksWanted = 0

    /// Folga de luz e de água na malha de cada rua.
    var sparePower = Array(repeating: 0, count: Land.count)
    var spareWater = Array(repeating: 0, count: Land.count)
    var web = Array(repeating: -1, count: Land.count)

    public struct Supply: Equatable, Sendable {
        public internal(set) var made = 0
        public internal(set) var used = 0
    }

    public var jobs: Int { shopJobs + workJobs }

    public func wanted(_ block: Block) -> Int {
        switch block {
        case .homes: homesWanted
        case .shops: shopsWanted
        case .works: worksWanted
        default: 0
        }
    }

    init() {}

    init(of town: AlvaraState) {
        findRoads(town)
        (hasPower, power, sparePower) = distribute(town) { $0 == .coal || $0 == .solar }
        (hasWater, water, spareWater) = distribute(town) { $0 == .tower }
        spread(town)
        drive(town)
        appraise(town)
        count(town)
    }

    // MARK: Malha

    /// Numera as malhas de ruas ligadas e acha a rua de cada casa: a da maior malha a até duas casas.
    private mutating func findRoads(_ town: AlvaraState) {
        var sizes: [Int] = []
        for start in 0..<Land.count where town.blocks[start].isRoad && web[start] < 0 {
            var queue = [start], head = 0
            web[start] = sizes.count
            while head < queue.count {
                for next in Land.neighbors[queue[head]] where town.blocks[next].isRoad && web[next] < 0 {
                    web[next] = sizes.count
                    queue.append(next)
                }
                head += 1
            }
            sizes.append(queue.count)
        }
        for cell in 0..<Land.count where town.blocks[cell] != .empty && !town.blocks[cell].isRoad {
            var best = (size: 0, distance: 9)
            Land.disc(cell, radius: 2) { road, distance in
                guard web[road] >= 0 else { return }
                let size = sizes[web[road]]
                if size > best.size || size == best.size && distance < best.distance {
                    best = (size, distance)
                    access[cell] = road
                }
            }
        }
    }

    /// Leva luz ou água pela malha. Se não dá para todos, quem está mais longe da fonte fica sem.
    private func distribute(_ town: AlvaraState, _ isSource: (Block) -> Bool) -> ([Bool], Supply, [Int]) {
        var served = Array(repeating: false, count: Land.count), supply = Supply()
        var left = Array(repeating: 0, count: Land.count), spare = Array(repeating: 0, count: Land.count)
        var distance = Array(repeating: -1, count: Land.count), queue: [Int] = [], head = 0
        for cell in 0..<Land.count where isSource(town.blocks[cell]) && access[cell] >= 0 {
            let road = access[cell]
            left[web[road]] += town.blocks[cell].supply
            supply.made += town.blocks[cell].supply
            if distance[road] < 0 {
                distance[road] = 0
                queue.append(road)
            }
        }
        while head < queue.count {
            for next in Land.neighbors[queue[head]] where web[next] >= 0 && distance[next] < 0 {
                distance[next] = distance[queue[head]] + 1
                queue.append(next)
            }
            head += 1
        }
        let users = (0..<Land.count)
            .filter { access[$0] >= 0 && distance[access[$0]] >= 0 && (town.blocks[$0].isZone || town.blocks[$0].isService) }
            .sorted { (distance[access[$0]], $0) < (distance[access[$1]], $1) }
        for cell in users {
            let use = town.blocks[cell].use(level: Int(town.levels[cell])), net = web[access[cell]]
            supply.used += use
            if left[net] >= max(1, use) {
                left[net] -= use
                served[cell] = true
            } else if use > 0 {
                // Quem vem depois também fica sem: a luz acaba num ponto só, fácil de ver no mapa.
                left[net] = 0
            }
        }
        for cell in 0..<Land.count where web[cell] >= 0 { spare[cell] = left[web[cell]] }
        return (served, supply, spare)
    }

    // MARK: Vizinhança

    private mutating func spread(_ town: AlvaraState) {
        for cell in 0..<Land.count {
            let block = town.blocks[cell], level = Int(town.levels[cell])
            let dirt = block == .coal ? 28 : block == .works ? [0, 10, 15, 20][level] : 0
            if dirt > 0 {
                let radius = block == .coal ? 6 : 5
                Land.disc(cell, radius: radius) { pollution[$0] += dirt * (radius + 1 - $1) / (radius + 1) }
            }
            if block == .homes, level > 0 {
                Land.disc(cell, radius: 6) { other, _ in customers[other] += block.capacity(level: level) }
            }
            if block.isService, hasPower[cell], hasWater[cell] {
                Land.disc(cell, radius: block.reach) { other, _ in
                    if block == .school { hasSchool[other] = true } else { hasClinic[other] = true }
                }
            }
        }
        for cell in 0..<Land.count { pollution[cell] = min(100, pollution[cell]) }
    }

    /// Cada morador vai ao trabalho mais perto. Uma avenida conta metade da distância.
    private mutating func drive(_ town: AlvaraState) {
        let far = Int.max
        var distance = Array(repeating: far, count: Land.count), parent = Array(repeating: -1, count: Land.count)
        var buckets: [[Int]] = [[]], order: [Int] = []
        for cell in 0..<Land.count where town.levels[cell] > 0 && access[cell] >= 0 && town.blocks[cell] != .homes {
            let road = access[cell]
            if distance[road] != 0 {
                distance[road] = 0
                buckets[0].append(road)
            }
        }
        var step = 0
        while step < buckets.count {
            var index = 0
            while index < buckets[step].count {
                let road = buckets[step][index]
                index += 1
                guard distance[road] == step else { continue }
                order.append(road)
                for next in Land.neighbors[road] where web[next] >= 0 {
                    let total = step + (town.blocks[next] == .avenue ? 1 : 2)
                    guard total < distance[next] else { continue }
                    distance[next] = total
                    parent[next] = road
                    while buckets.count <= total { buckets.append([]) }
                    buckets[total].append(next)
                }
            }
            step += 1
        }
        var load = Array(repeating: 0, count: Land.count)
        for cell in 0..<Land.count where town.blocks[cell] == .homes && access[cell] >= 0 {
            load[access[cell]] += Block.homes.capacity(level: Int(town.levels[cell])) / 2
        }
        for road in order.reversed() where parent[road] >= 0 { load[parent[road]] += load[road] }
        for road in order { traffic[road] = load[road] * 100 / (town.blocks[road] == .avenue ? 900 : 250) }
    }

    private mutating func appraise(_ town: AlvaraState) {
        var water = Array(repeating: 0, count: Land.count), woods = water, parks = water
        for cell in 0..<Land.count {
            if town.ground[cell] == .water {
                Land.disc(cell, radius: 3) { water[$0] = max(water[$0], 12 - 3 * $1) }
            } else if town.ground[cell] == .woods {
                Land.disc(cell, radius: 2) { woods[$0] = max(woods[$0], 8 - 2 * $1) }
            }
            if town.blocks[cell] == .park, access[cell] >= 0 {
                Land.disc(cell, radius: 4) { parks[$0] += 14 - 2 * $1 }
            }
        }
        for cell in 0..<Land.count {
            var total = 42 + water[cell] + woods[cell] + min(24, parks[cell])
            total += (hasSchool[cell] ? 8 : 0) + (hasClinic[cell] ? 8 : 0)
            total -= pollution[cell] + jam(cell) / 4
            value[cell] = min(100, max(0, total))
        }
    }

    /// Quanto o trânsito da rua da casa passa do que ela aguenta, até 100.
    func jam(_ cell: Int) -> Int {
        let road = web[cell] >= 0 ? cell : access[cell]
        return road < 0 ? 0 : min(100, max(0, traffic[road] - 100))
    }

    // MARK: Procura

    private mutating func count(_ town: AlvaraState) {
        var weight = 0
        for cell in 0..<Land.count where town.levels[cell] > 0 {
            let people = town.blocks[cell].capacity(level: Int(town.levels[cell]))
            switch town.blocks[cell] {
            case .homes:
                population += people
                weight += people * value[cell]
            case .shops: shopJobs += people
            default: workJobs += people
            }
        }
        if population > 0 { comfort = weight / population }
        appeal = min(100, max(20, 60 + comfort / 2 - 3 * (town.tax - 9)))
        // O que vem de fora faz a primeira rua crescer; o resto depende do que já existe.
        homesWanted = (jobs * 2 + 260) * appeal / 100 - population
        shopsWanted = population * 22 / 100 + 12 - shopJobs
        worksWanted = (population * 28 / 100 + 40) * min(100, 118 - 2 * town.tax) / 100 - workJobs
    }

    // MARK: Por que não cresce

    /// O que impede o lote de estar no nível dado. `margin` afrouxa as exigências para quem já está nele.
    func obstacle(_ cell: Int, level: Int, margin: Int, in town: AlvaraState) -> Reason? {
        guard access[cell] >= 0 else { return .noRoad }
        guard hasPower[cell] else { return .noPower }
        guard hasWater[cell] else { return .noWater }
        switch town.blocks[cell] {
        case .homes:
            let needs = [0, 18, 50, 68][level]
            if value[cell] < needs - margin {
                return pollution[cell] >= 15 ? .polluted : jam(cell) >= 40 ? .jammed : .lowValue(needs: needs)
            }
            if level >= 2, !hasSchool[cell] { return .noSchool }
            if level >= 3, !hasClinic[cell] { return .noClinic }
        case .shops:
            let needs = [0, 0, 300, 900][level]
            if customers[cell] < needs * (100 - margin * 2) / 100 { return .fewCustomers(needs: needs) }
        case .works:
            if level >= 2, !touchesAvenue(cell, town) { return .noAvenue }
            if level >= 3, !hasSchool[cell] { return .noSchool }
        default: break
        }
        return nil
    }

    private func touchesAvenue(_ cell: Int, _ town: AlvaraState) -> Bool {
        var found = false
        Land.disc(cell, radius: 2) { other, _ in found = found || town.blocks[other] == .avenue }
        return found
    }

    /// O que impede o lote de subir de nível, ou `nil` se ele pode crescer ou já está no topo.
    public func blocker(_ cell: Int, in town: AlvaraState) -> Reason? {
        let block = town.blocks[cell], level = Int(town.levels[cell])
        guard block.isZone, level < 3 else { return nil }
        if let reason = obstacle(cell, level: level + 1, margin: 0, in: town) { return reason }
        let more = block.use(level: level + 1) - block.use(level: level)
        if sparePower[access[cell]] < more { return .noPower }
        if spareWater[access[cell]] < more { return .noWater }
        return wanted(block) > 0 ? nil : .noDemand
    }

    /// Por que uma obra da prefeitura está parada.
    public func outage(_ cell: Int, in town: AlvaraState) -> Reason? {
        let block = town.blocks[cell]
        guard block != .empty, !block.isRoad, !block.isZone else { return nil }
        if access[cell] < 0 { return .noRoad }
        guard block.isService else { return nil }
        return !hasPower[cell] ? .noPower : !hasWater[cell] ? .noWater : nil
    }

    /// O que está fazendo o lote perder gente.
    public func trouble(_ cell: Int, in town: AlvaraState) -> Reason? {
        guard town.levels[cell] > 0 else { return nil }
        return obstacle(cell, level: Int(town.levels[cell]), margin: 12, in: town)
    }
}
