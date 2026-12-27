public struct Village: Codable, Hashable, Sendable {
    public internal(set) var tile: Int
    /// `nobody` se o povo dela caiu.
    public internal(set) var owner: Int
    public internal(set) var level = 1
    /// Moradores além dos que o nível já contou.
    public internal(set) var growth = 0
    public internal(set) var isCapital = false
    public internal(set) var hasWall = false
    /// Já festejou nesta vez.
    public internal(set) var hasFeasted = false
    /// Víveres a mais por vez, das melhorias.
    public internal(set) var bonus = 0

    public static let topLevel = 6
    /// Moradores para o próximo nível, ou `nil` no último.
    public var needed: Int? { level < Self.topLevel ? level + 2 : nil }
    /// Quanto os moradores ferem, a cada vez, um inimigo dentro da vila.
    public var militia: Int { (isCapital ? 5 : 2) + level }
    /// Quantas tropas ela sustenta.
    public var capacity: Int { level + 1 }
}

public struct Troop: Codable, Hashable, Sendable {
    public internal(set) var tile: Int
    public internal(set) var owner: Int
    public internal(set) var kind: UnitKind
    public internal(set) var health = UnitKind.health
    /// A vila que a sustenta, ou `nowhere` se ela se perdeu, ou se quem olha não a conhece.
    public internal(set) var home: Int
    public internal(set) var hasMoved = false
    public internal(set) var hasStruck = false
}

public struct Strike: Codable, Hashable, Sendable {
    public internal(set) var from: Int, to: Int
    public internal(set) var attacker: Int, defender: Int
    public internal(set) var attackerKind: UnitKind, defenderKind: UnitKind
    public internal(set) var damage: Int
    /// O que quem ataca leva de volta.
    public internal(set) var answer: Int
    public internal(set) var killsDefender: Bool, killsAttacker: Bool
}

public enum Event: Codable, Hashable, Sendable {
    case founded(Int, at: Int)
    case took(Int, from: Int, at: Int)
    case grew(Int, at: Int, level: Int)
    case struck(Strike)
    case fell(Int, by: Int)
    /// Os moradores feriram quem cercava a vila.
    case resisted(Int, at: Int, damage: Int, kills: Bool)
    case learned(Int, Skill)
}

/// Um acontecimento e quem o viu na hora: descobrir a casa depois não conta o que houve nela.
public struct News: Codable, Hashable, Sendable {
    public internal(set) var event: Event
    public internal(set) var round: Int
    var witnesses: UInt8

    /// O que `new` tem de novo em relação a `old`. As listas perdem o começo a cada rodada, então o que vale é onde o fim
    /// de uma encontra o começo da outra. Desfazer não conta nada.
    public static func fresh(from old: [News], to new: [News]) -> [News] {
        if old.starts(with: new) { return [] }
        let shared = (0...min(old.count, new.count)).last { old.suffix($0).elementsEqual(new.prefix($0)) } ?? 0
        return Array(new.dropFirst(shared))
    }
}

public struct NascenteState: Codable, Equatable, Sendable {
    public enum Phase: Codable, Hashable, Sendable {
        case act
        /// Uma vila subiu de nível: nada mais acontece até a escolha.
        case choose(village: Int)
        case over(winners: [Int])
    }

    public static let nobody = -1
    public static let nowhere = -1

    public let options: NascenteOptions
    public internal(set) var terrain: [Terrain]
    public internal(set) var goods: [Goods]
    /// Roça, mina ou feira. A estrada fica à parte, porque convive com as outras.
    public internal(set) var works: [Work?]
    public internal(set) var roads = TileSet()
    /// De que povo é cada casa, e de que vila.
    public internal(set) var owner: [Int8]
    public internal(set) var home: [Int16]
    /// As duas listas seguem a ordem das casas, que não conta nada sobre o que está escondido.
    public internal(set) var villages: [Village] = []
    public internal(set) var troops: [Troop] = []

    public internal(set) var seen: [TileSet]
    public internal(set) var food: [Int]
    var skills: [UInt16]
    /// O próximo saber sai pela metade, tantas vezes.
    public internal(set) var lessons: [Int]
    /// Público, e somado aos poucos: não dá para calculá-lo a partir do que um lugar vê.
    public internal(set) var prestige: [Int]
    /// O ramo de saberes em que cada povo começou.
    public internal(set) var origin: [Int]
    public internal(set) var isAlive: [Bool]
    public internal(set) var isPerson: [Bool]

    public internal(set) var turn: Int
    public internal(set) var first: Int
    public internal(set) var round = 1
    public internal(set) var phase = Phase.act
    public internal(set) var news: [News] = []

    // MARK: Consultas

    public var grid: HexGrid { options.grid }
    public var seats: Range<Int> { 0..<options.players }
    public var isOver: Bool { if case .over = phase { true } else { false } }

    public func village(at tile: Int) -> Village? { villages.first { $0.tile == tile } }
    public func troop(at tile: Int) -> Troop? { troops.first { $0.tile == tile } }
    func index(ofVillage tile: Int) -> Int? { villages.firstIndex { $0.tile == tile } }
    func index(ofTroop tile: Int) -> Int? { troops.firstIndex { $0.tile == tile } }

    public func knows(_ skill: Skill, _ seat: Int) -> Bool { skills[seat] & skill.bit != 0 }
    public func skillCount(_ seat: Int) -> Int { skills[seat].nonzeroBitCount }
    public func villageCount(_ seat: Int) -> Int { villages.count { $0.owner == seat } }
    /// O que decide a contagem: prestígio, ou vilas e depois prestígio.
    public func standing(_ seat: Int) -> Int { options.aim == .prestige ? prestige[seat] : villageCount(seat) * 100_000 + prestige[seat] }
    public func supported(by village: Int) -> Int { troops.count { $0.home == village } }

    public func cost(of skill: Skill, for seat: Int) -> Int {
        let more = max(0, villageCount(seat) - 1)
        let full = [5, 9, 14][skill.tier - 1] + more * skill.tier
        return lessons[seat] > 0 ? (full + 1) / 2 : full
    }

    public func canStudy(_ skill: Skill, _ seat: Int) -> Bool {
        !knows(skill, seat) && skill.parent.map { knows($0, seat) } ?? true
    }

    /// Um inimigo dentro da vila.
    public func isBesieged(_ village: Village) -> Bool { troop(at: village.tile).map { $0.owner != village.owner } ?? false }

    /// As vilas do povo ligadas à capital por estrada.
    public func linked(_ seat: Int) -> [Int] {
        guard roads.count > 0, let capital = villages.first(where: { $0.owner == seat && $0.isCapital }) else { return [] }
        var reached = TileSet(), queue = [capital.tile], next = 0, result: [Int] = []
        reached.insert(capital.tile)
        while next < queue.count {
            for tile in grid.neighbors[queue[next]] where !reached.contains(tile) {
                let isMine = village(at: tile)?.owner == seat
                guard isMine || (roads.contains(tile) && (owner[tile] < 0 || Int(owner[tile]) == seat)) else { continue }
                reached.insert(tile)
                queue.append(tile)
                if isMine { result.append(tile) }
            }
            next += 1
        }
        return result
    }

    public func marketIncome(at tile: Int) -> Int {
        min(3, grid.neighbors[tile].count { (works[$0] == .farm || works[$0] == .mine) && owner[$0] == owner[tile] })
    }

    /// Víveres que a vila rende por vez.
    public func income(of village: Village, isLinked: Bool) -> Int {
        guard !isBesieged(village), village.owner >= 0 else { return 0 }
        var total = village.level + village.bonus + (village.isCapital ? 2 : 0)
        for tile in grid.disk(village.tile, 2) where works[tile] == .market && Int(home[tile]) == village.tile { total += marketIncome(at: tile) }
        if isLinked { total += knows(.couriers, village.owner) ? 2 : 1 }
        return total
    }

    /// As vilas que o lugar perdeu desde a última vez dele e que ainda não retomou.
    public func losses(of seat: Int) -> [Event] {
        let players = options.players, mine = (seat - first + players) % players
        return news.compactMap { news in
            guard case .took(let taker, let old, let tile) = news.event, old == seat, village(at: tile)?.owner != seat else { return nil }
            let place = (taker - first + players) % players
            return news.round == round && place < mine || news.round == round - 1 && place > mine ? news.event : nil
        }
    }

    public func income(_ seat: Int) -> Int {
        let links = linked(seat)
        return villages.reduce(0) { $1.owner == seat ? $0 + income(of: $1, isLinked: links.contains($1.tile)) : $0 }
    }
}

public enum NascenteError: Error { case badOptions }
