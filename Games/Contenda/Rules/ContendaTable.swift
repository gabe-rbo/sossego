import SuiteCore

public enum Phase: Codable, Equatable, Sendable {
    /// Trocar cartas e pôr as tropas da vez.
    case place
    case attack
    /// Conquistou: pode levar até mais `extra` tropas.
    case occupy(from: Int, to: Int, extra: Int)
    /// Já começou a remanejar e não ataca mais nesta vez.
    case redeploy
    case over(winner: Int, Ending)
}

public enum Ending: String, Codable, Sendable {
    /// Cumpriu o objetivo.
    case goal
    /// Só restou um.
    case last
    /// Acabaram as rodadas.
    case rounds
    /// Todas as pessoas da mesa foram eliminadas.
    case peopleOut
}

/// O resultado de um ataque, com os dados da última rolagem.
public struct Battle: Codable, Equatable, Sendable {
    public var from: Int
    public var to: Int
    public var attacker: Int
    /// -1 se a terra não era de ninguém.
    public var defender: Int
    public var attackDice: [Int]
    public var defenseDice: [Int]
    public var attackLosses = 0
    public var defenseLosses = 0
    public var rolls = 0
    public var isConquest = false
}

public enum News: Codable, Equatable, Sendable {
    case began(Int, troops: Int)
    case placed(Int, at: Int, count: Int)
    case exchanged(Int, troops: Int)
    case fought(Battle)
    case eliminated(Int, by: Int)
    case moved(Int, from: Int, to: Int, count: Int)
    case drew(Int)
    case won(Int)
}

/// O que todos à mesa veem.
public struct ContendaTable: Codable, Equatable, Sendable {
    public static let nobody: Int8 = -1
    static let newsLimit = 40

    public internal(set) var options: ContendaOptions
    /// Dono de cada terra, ou `nobody`.
    public internal(set) var owner: [Int8]
    public internal(set) var troops: [Int16]
    public internal(set) var isAlive: [Bool]
    public internal(set) var turn: Int
    public internal(set) var first: Int
    public internal(set) var round = 1
    public internal(set) var phase = Phase.place
    /// Tropas que podem ir a qualquer terra.
    public internal(set) var reserve = 0
    /// Tropas que só entram em cada região.
    public internal(set) var regional: [Int]
    public internal(set) var cardCounts: [Int]
    /// Trocas já feitas na mesa.
    public internal(set) var exchanges = 0
    /// Conquistou nesta vez: ganha uma carta no fim.
    public internal(set) var hasConquered = false
    /// Já atacou ou remanejou nesta vez, e não pode mais trocar cartas.
    public internal(set) var hasActed = false
    /// Tropas que chegaram a cada terra neste remanejamento e já não se movem.
    public internal(set) var arrived: [Int16]
    /// O último ataque desta vez.
    public internal(set) var battle: Battle?
    public internal(set) var news: [News] = []
    public internal(set) var newsCount = 0
    /// Lugares de pessoas.
    public internal(set) var isPerson: [Bool]

    public var world: World { options.world }
    public var seats: Range<Int> { 0..<options.players }
    public var isOver: Bool { if case .over = phase { true } else { false } }

    public func lands(_ seat: Int) -> Int { owner.count { $0 == seat } }
    public func army(_ seat: Int) -> Int { owner.indices.reduce(0) { owner[$1] == seat ? $0 + Int(troops[$1]) : $0 } }
    public func holds(_ seat: Int, region: Int) -> Bool { world.regions[region].territories.allSatisfy { owner[$0] == seat } }

    /// Tropas a receber no começo da vez, sem contar trocas: as livres e as de cada região.
    public func income(_ seat: Int) -> (free: Int, regional: [Int]) {
        var free = max(3, lands(seat) / options.landsPerTroop)
        var regional = world.regions.indices.map { holds(seat, region: $0) ? world.regions[$0].bonus : 0 }
        if !options.keepsBonusHome {
            free += regional.reduce(0, +)
            regional = regional.map { _ in 0 }
        }
        return (free, regional)
    }

    public var waiting: Int { reserve + regional.reduce(0, +) }
    /// Quantas tropas ainda cabem em uma terra da vez.
    public func room(at place: Int) -> Int { owner[place] == turn ? reserve + regional[world.region[place]] : 0 }

    /// Com cinco cartas ou mais é preciso trocar antes de pôr tropas.
    public var mustExchange: Bool { phase == .place && cardCounts[turn] >= 5 }
    public var canExchange: Bool { options.exchange != .none && (phase == .place || phase == .attack && !hasActed) }
    /// Ninguém ataca na rodada de abertura.
    public var isPeace: Bool { options.opensInPeace && round == 1 }

    public func canAttack(from: Int, to: Int) -> Bool {
        phase == .attack && !isPeace && owner.indices.contains(from) && owner.indices.contains(to)
            && owner[from] == turn && owner[to] != turn && troops[from] > 1 && world.areNeighbors(from, to)
    }

    /// Chance de conquistar se o ataque for até o fim.
    public func chance(from: Int, to: Int) -> Double {
        Double(Odds.with(defenseDice: options.defenseDice).chance(Int(troops[from]), Int(troops[to])))
    }

    /// Quantas tropas de uma terra ainda podem se mover nesta vez.
    public func movable(_ place: Int) -> Int {
        guard owner[place] == turn else { return 0 }
        switch phase {
        case .attack: return Int(troops[place]) - 1
        case .redeploy where options.redeploy == .neighbors: return Int(min(troops[place] - 1, troops[place] - arrived[place]))
        default: return 0
        }
    }

    public func canRedeploy(from: Int, to: Int) -> Bool {
        guard owner.indices.contains(from), owner.indices.contains(to), from != to, owner[from] == turn, owner[to] == turn, movable(from) > 0 else { return false }
        return options.redeploy == .neighbors ? world.areNeighbors(from, to) : reach(from).contains(to)
    }

    /// Terras ligadas a esta por terras do mesmo dono.
    public func reach(_ start: Int) -> Set<Int> {
        var found: Set<Int> = [start], stack = [start]
        while let place = stack.popLast() {
            for next in world.neighbors[place] where owner[next] == owner[start] && found.insert(next).inserted { stack.append(next) }
        }
        return found
    }

    /// Quem está à frente: mais terras, depois mais tropas, depois quem jogou mais tarde na rodada.
    public var leader: Int {
        seats.max { a, b in
            (lands(a), army(a), order(a)) < (lands(b), army(b), order(b))
        }!
    }

    func order(_ seat: Int) -> Int { (seat - first + options.players) % options.players }

    mutating func tell(_ event: News) {
        news.append(event)
        newsCount += 1
        if news.count > Self.newsLimit { news.removeFirst(news.count - Self.newsLimit) }
    }
}
