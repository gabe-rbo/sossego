import SuiteCore

/// O que o computador move na cabeça: donos e tropas.
struct Board {
    var owner: [Int8]
    var troops: [Int16]
    var hasConquered: Bool
}

/// Quanto pesa cada coisa, conferido em partidas do computador contra si mesmo.
struct Weights: Sendable {
    /// Parte da força da mesa: tropas e o que rendem as terras.
    var share: Float = 10
    /// Regiões inteiras, pelo bônus e pela chance de continuar com elas.
    var hold: Float = 1.6
    /// Regiões pela metade.
    var progress: Float = 1.2
    /// Terras da divisa que podem cair logo.
    var danger: Float = 1.5
    /// Tropas longe da divisa, que não fazem nada.
    var idle: Float = 1.2
    /// A carta de quem conquistou.
    var card: Float = 0.55
    /// O próprio objetivo.
    var goal: Float = 5
    /// Quantas vezes de reforço contam como força.
    var income: Float = 2.5
    /// A força do rival mais forte.
    var rival: Float = 2
    /// Tropas que um vizinho deve receber antes de atacar.
    var reinforcement: Float = 3

    static let standard = Weights()
}

/// Avalia uma posição para um lugar, com o que ele pode saber.
struct Judge {
    let world: World
    let options: ContendaOptions
    let odds: Odds
    let seat: Int
    let goal: Goal
    let weights: Weights
    let cardValue: Float
    let cards: [Int]
    let players: Int
    /// Vizinhos em uma lista só: os de `place` vão de `first[place]` a `first[place + 1]`.
    private let links: [Int]
    private let first: [Int]
    private let aim: Aim

    static let victory: Float = 60

    init(_ view: ContendaRules.Observation, weights: Weights) {
        let table = view.table
        world = table.world
        options = table.options
        odds = .with(defenseDice: options.defenseDice)
        seat = view.seat
        goal = view.goal
        self.weights = weights
        players = options.players
        cards = table.cardCounts
        // Uma carta é um terço de uma troca, quase sempre.
        cardValue = options.exchange == .none ? 0 : Float(options.exchange == .fixed ? 7 : ContendaCards.growingValue(table.exchanges)) / 3.6
        links = world.neighbors.flatMap { $0 }
        first = world.neighbors.reduce(into: [0]) { $0.append($0.last! + $1.count) }
        aim = Aim(view.goal, lands: world.count)
    }

    /// Um objetivo pronto para contas rápidas.
    private enum Aim {
        case lands(Int, cap: Bool)
        case garrisons(Int)
        /// Um bit por região.
        case regions(Int, count: Int, plusOne: Bool)
        case eliminate(Int)
        case nothing

        init(_ goal: Goal, lands: Int) {
            self = switch goal {
            case .last: .lands(lands, cap: false)
            case .hidden: .nothing
            case .lands(let count): .lands(count, cap: true)
            case .garrisons(let count): .garrisons(count)
            case .regions(let wanted, let plusOne): .regions(wanted.reduce(0) { $0 | 1 << $1 }, count: wanted.count, plusOne: plusOne)
            case .eliminate(let target): .eliminate(target)
            }
        }
    }

    /// Números que servem a todos os lugares de uma vez, em memória da pilha: esta conta se repete milhares de vezes por jogada.
    private struct Tally {
        let lands: UnsafeMutableBufferPointer<Int>
        let troops: UnsafeMutableBufferPointer<Int>
        let garrisons: UnsafeMutableBufferPointer<Int>
        /// A parte que cada lugar tem de cada região.
        let part: UnsafeMutableBufferPointer<Float>
        /// Terras de cada lugar em cada região.
        let inRegion: UnsafeMutableBufferPointer<Int>
        /// A chance de quem olha seguir com cada região.
        let safety: UnsafeMutableBufferPointer<Float>
    }

    private func progress(_ goal: Aim, _ who: Int, _ tally: Tally) -> Float {
        let regions = world.regions.count
        switch goal {
        case .nothing: return 0
        case .lands(let count, let cap):
            let part = Float(tally.lands[who]) / Float(count)
            return cap ? min(1, part) : part
        case .garrisons(let count): return min(1, (0.6 * Float(tally.garrisons[who]) + 0.4 * Float(min(count, tally.lands[who]))) / Float(count))
        case .regions(let wanted, let count, let plusOne):
            var sum: Float = 0, other: Float = 0
            for region in 0..<regions {
                let part = tally.part[who * regions + region]
                if wanted >> region & 1 == 1 { sum += part } else { other = max(other, part) }
            }
            return plusOne ? (sum + other) / Float(count + 1) : sum / Float(count)
        case .eliminate(let target):
            guard tally.lands[target] > 0 else { return 1 }
            let fair = Float(world.count) / Float(players)
            return max(0, 1 - (0.7 * Float(tally.lands[target]) + 0.3 * Float(tally.troops[target]) / 2) / fair) * 0.95
        }
    }

    func value(_ board: Board) -> Float {
        let regions = world.regions.count
        return withUnsafeTemporaryAllocation(of: Int.self, capacity: players * (3 + regions)) { counts in
            withUnsafeTemporaryAllocation(of: Float.self, capacity: players * regions + regions) { parts in
                counts.initialize(repeating: 0)
                parts.initialize(repeating: 1)
                func slice(_ index: Int) -> UnsafeMutableBufferPointer<Int> { .init(rebasing: counts[(index * players)..<((index + 1) * players)]) }
                let tally = Tally(
                    lands: slice(0), troops: slice(1), garrisons: slice(2), part: .init(rebasing: parts[..<(players * regions)]),
                    inRegion: .init(rebasing: counts[(3 * players)...]), safety: .init(rebasing: parts[(players * regions)...]))
                return board.owner.withUnsafeBufferPointer { owner in
                    board.troops.withUnsafeBufferPointer { troops in
                        links.withUnsafeBufferPointer { links in value(owner, troops, links, hasConquered: board.hasConquered, tally) }
                    }
                }
            }
        }
    }

    private func value(_ owner: UnsafeBufferPointer<Int8>, _ troops: UnsafeBufferPointer<Int16>, _ links: UnsafeBufferPointer<Int>, hasConquered: Bool, _ tally: Tally) -> Float {
        let regions = world.regions.count
        for place in owner.indices where owner[place] >= 0 {
            let who = Int(owner[place])
            tally.lands[who] += 1
            tally.troops[who] += Int(troops[place])
            if troops[place] >= 2 { tally.garrisons[who] += 1 }
            tally.inRegion[who * regions + world.region[place]] += 1
        }
        for region in 0..<regions {
            let size = Float(world.regions[region].territories.count)
            for who in 0..<players { tally.part[who * regions + region] = Float(tally.inRegion[who * regions + region]) / size }
        }
        let own = progress(aim, seat, tally)
        if own >= 1 { return Self.victory }
        if tally.lands[seat] == 0 { return -Self.victory }

        // Força de cada um.
        var total: Float = 0, mine: Float = 0, strongest: Float = 0, rivals = 0
        for who in 0..<players where tally.lands[who] > 0 {
            var income = max(3, tally.lands[who] / options.landsPerTroop)
            for region in 0..<regions where tally.part[who * regions + region] == 1 { income += world.regions[region].bonus }
            let strength = Float(tally.troops[who]) + weights.income * Float(income) + Float(cards[who]) * cardValue
            total += strength
            if who == seat { mine = strength } else {
                rivals += 1
                strongest = max(strongest, strength)
            }
        }
        if rivals == 0 { return Self.victory }
        // As cartas de quem saiu são de quem o tirou.
        for who in 0..<players where who != seat && tally.lands[who] == 0 && cards[who] > 0 {
            mine += Float(cards[who]) * cardValue
            total += Float(cards[who]) * cardValue
        }
        var value = (weights.share * mine - weights.rival * strongest) / total

        let wave = Int(weights.reinforcement.rounded())
        // Divisas: o que pode cair e o que está parado.
        var danger: Float = 0, idle: Float = 0
        let me = Int8(seat)
        for place in owner.indices where owner[place] == me {
            let around = first[place]..<first[place + 1]
            var largest = 0, others = 0
            for link in around where owner[links[link]] != me && owner[links[link]] >= 0 {
                let count = Int(troops[links[link]])
                largest = max(largest, count)
                others += count - 1
            }
            let count = Int(troops[place])
            if largest == 0 {
                if count > 1 {
                    let isNear = around.contains { link in
                        let next = links[link]
                        return owner[next] != me || (first[next]..<first[next + 1]).contains { owner[links[$0]] != me }
                    }
                    idle += Float(count - 1) * (isNear ? 0.6 : 1)
                }
            } else {
                // O dono da maior tropa ao lado ainda recebe reforço antes de atacar.
                let fall = odds.chance(largest + wave + others / 4, count)
                danger += fall
                tally.safety[world.region[place]] *= 1 - 0.8 * fall
            }
        }
        value -= weights.danger * danger / Float(tally.lands[seat]).squareRoot() / 3
        value -= weights.idle * idle / Float(max(6, tally.troops[seat]))
        for region in 0..<regions {
            let held = tally.inRegion[seat * regions + region], size = world.regions[region].territories.count, bonus = Float(world.regions[region].bonus)
            if held == size {
                value += weights.hold * bonus / 5 * (0.25 + 0.75 * tally.safety[region])
            } else if held > 0 {
                let part = Float(held) / Float(size)
                value += weights.progress * bonus / 5 * part * part * 0.6
            }
        }
        if hasConquered, options.exchange != .none { value += weights.card }
        value += weights.goal * own * own
        return value
    }
}
