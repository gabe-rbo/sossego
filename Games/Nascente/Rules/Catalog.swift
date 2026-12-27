public enum Terrain: UInt8, Codable, Sendable {
    /// Só na visão de um lugar: ainda não descoberta.
    case unknown
    case field, wood, hill, water
}

/// O que uma casa oferece antes de ser trabalhada.
public enum Goods: UInt8, Codable, Sendable {
    case none, fruit, game, fish, soil, ore
    /// Onde se funda uma vila.
    case spring
}

/// O que se faz em uma casa do próprio território.
public enum Work: UInt8, CaseIterable, Codable, Sendable {
    /// Colhe a fruta, a caça ou o peixe. Some depois de feita.
    case gather
    case farm, mine, market, road
    /// Na casa da vila. A festa pode se repetir, uma por vez em cada vila.
    case wall, feast

    public var cost: Int {
        switch self {
        case .gather, .road: 2
        case .farm: 4
        case .mine, .market: 5
        case .feast, .wall: 6
        }
    }

    /// O saber que ele pede. Pescar também pede um, mas depende do que há na casa.
    public var skill: Skill? {
        switch self {
        case .gather: nil
        case .farm: .farming
        case .mine: .mining
        case .market: .trade
        case .road: .roads
        case .wall: .forge
        case .feast: .feasts
        }
    }

    /// Moradores que chegam à vila.
    public var growth: Int {
        switch self {
        case .gather, .feast: 1
        case .farm, .mine: 2
        case .market, .road, .wall: 0
        }
    }
}

public enum Skill: UInt8, CaseIterable, Codable, Sendable {
    case farming, feasts, trade
    case riding, roads, couriers
    case climbing, mining, forge
    case fishing, archery, engines

    public var branch: Int { Int(rawValue) / 3 }
    /// 1, 2 ou 3.
    public var tier: Int { Int(rawValue) % 3 + 1 }
    public var prestige: Int { 8 * tier }
    public var parent: Skill? { tier == 1 ? nil : Skill(rawValue: rawValue - 1) }

    static func first(of branch: Int) -> Skill { Skill(rawValue: UInt8(branch * 3))! }
    var bit: UInt16 { 1 << UInt16(rawValue) }
}

public enum UnitKind: UInt8, CaseIterable, Codable, Sendable {
    case scout, spear, archer, rider, engine, guardian

    public struct Stats: Sendable {
        public let cost: Int, attack: Int, defense: Int
        /// Passos em meios: campo custa 2, mata 3, serra 4 e estrada 1.
        public let pace: Int
        public let range: Int, sight: Int
    }

    public var stats: Stats { Self.table[Int(rawValue)] }

    private static let table = [
        Stats(cost: 2, attack: 5, defense: 5, pace: 7, range: 1, sight: 2),
        Stats(cost: 4, attack: 10, defense: 10, pace: 4, range: 1, sight: 1),
        Stats(cost: 5, attack: 9, defense: 5, pace: 4, range: 2, sight: 1),
        Stats(cost: 6, attack: 12, defense: 7, pace: 6, range: 1, sight: 1),
        Stats(cost: 8, attack: 19, defense: 4, pace: 2, range: 3, sight: 1),
        Stats(cost: 8, attack: 16, defense: 18, pace: 3, range: 1, sight: 1),
    ]

    public static let health = 20

    public var skill: Skill? {
        switch self {
        case .scout, .spear: nil
        case .archer: .archery
        case .rider: .riding
        case .engine: .engines
        case .guardian: .forge
        }
    }
    /// O trabuco não atira na vez em que anda.
    public var strikesAfterMoving: Bool { self != .engine }
}

/// A melhoria que uma vila escolhe ao subir de nível.
public enum Reward: UInt8, CaseIterable, Codable, Sendable {
    case granary, bounty
    case borders, school
    case palisade, square
    case monument, barracks

    /// As duas que a vila oferece ao chegar a `level`.
    public static func choices(level: Int) -> [Reward] {
        switch level {
        case ...2: [.granary, .bounty]
        case 3: [.borders, .school]
        case 4: [.palisade, .square]
        default: [.monument, .barracks]
        }
    }

    public static let bountyFood = 5
    /// Quantos saberes a escola faz sair pela metade.
    public static let schoolLessons = 2
}
