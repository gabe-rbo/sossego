import SuiteCore

public struct IsletOptions: Codable, Hashable, Sendable {
    public enum Difficulty: String, CaseIterable, Codable, Sendable {
        case easy, normal, hard

        public var name: String {
            switch self {
            case .easy: "Folgada"
            case .normal: "Normal"
            case .hard: "Apertada"
            }
        }

        /// Quanto a meta do próximo lote cresce a cada lote ganho.
        var rise: Int {
            switch self {
            case .easy: 2
            case .normal: 3
            case .hard: 4
            }
        }
    }

    public var difficulty: Difficulty

    public init(difficulty: Difficulty = .normal) {
        self.difficulty = difficulty
    }

    public var recordMode: String { difficulty.rawValue }
}

public enum Ground: Int, Codable, Sendable {
    case sea, sand, grass, woods, rock
}

public enum Building: Int, CaseIterable, Codable, Sendable {
    case house, farm, mill, sawmill, quarry, fishery, market

    public var name: String {
        switch self {
        case .house: "Casa"
        case .farm: "Roça"
        case .mill: "Moinho"
        case .sawmill: "Serraria"
        case .quarry: "Pedreira"
        case .fishery: "Pesqueiro"
        case .market: "Mercado"
        }
    }

    /// Onde pode ser construído.
    public var grounds: [Ground] {
        switch self {
        case .house, .market: [.grass, .sand]
        case .farm, .sawmill: [.grass]
        case .mill: [.grass, .rock]
        case .quarry: [.rock]
        case .fishery: [.sand]
        }
    }

    /// O que vale só por estar de pé.
    public var base: Int { self == .house ? 2 : 1 }

    /// O que cada vizinho construído soma.
    public var neighbours: [Building: Int] {
        switch self {
        case .house: [.house: 2, .market: 3, .sawmill: -2, .quarry: -3]
        case .farm: [.farm: 1, .mill: 3, .house: 1]
        case .mill: [.farm: 4, .mill: -4]
        case .sawmill: [.sawmill: -5, .house: -1]
        case .quarry: [.quarry: -5, .house: -2]
        case .fishery: [.fishery: -4, .market: 3, .house: 1]
        case .market: [.house: 3, .farm: 2, .fishery: 2, .market: -8]
        }
    }

    /// O que cada casa de terreno livre por perto soma.
    public var surroundings: [Ground: Int] {
        switch self {
        case .sawmill: [.woods: 2]
        case .quarry: [.rock: 2]
        case .fishery: [.sea: 1]
        case .mill: [.woods: -1]
        default: [:]
        }
    }

    public var help: String {
        let where_ = grounds.map { ground in
            switch ground {
            case .sand: "na areia"
            case .grass: "na relva"
            case .rock: "na pedra"
            default: ""
            }
        }.joined(separator: " ou ")
        let sign = { (value: Int) in value > 0 ? "+\(value)" : "−\(-value)" }
        var effects = Building.allCases.compactMap { other in
            neighbours[other].map { "\(sign($0)) por \(other.name.lowercased())" }
        }
        if let woods = surroundings[.woods] { effects.append("\(sign(woods)) por mata") }
        if let rock = surroundings[.rock] { effects.append("\(sign(rock)) por pedra livre") }
        if let sea = surroundings[.sea] { effects.append("\(sign(sea)) por mar") }
        return "\(name), \(where_): \(base) e \(effects.joined(separator: ", "))."
    }
}

/// Um lote de obras que se ganha ao bater a meta.
public struct Pack: Codable, Equatable, Sendable {
    public var buildings: [Building]

    public init(_ buildings: [Building]) {
        self.buildings = buildings
    }

    static let all: [Pack] = [
        Pack([.house, .house, .house, .market]),
        Pack([.farm, .farm, .farm, .mill]),
        Pack([.sawmill, .sawmill, .house]),
        Pack([.fishery, .fishery, .house]),
        Pack([.quarry, .house, .house]),
        Pack([.house, .house, .farm, .farm]),
        Pack([.mill, .farm, .house]),
        Pack([.market, .fishery, .house]),
    ]
}

public enum IsletMove: Codable, Equatable, Sendable {
    case build(Building, GridPoint)
    /// Escolhe um dos lotes oferecidos.
    case take(Int)
    /// Vai para a próxima ilha.
    case sail
    /// Encerra a vila, mesmo com obras na mão.
    case finish
}

public struct IsletState: Codable, Equatable, Sendable {
    public static let size = GridSize(rows: 11, columns: 13)

    public var difficulty: IsletOptions.Difficulty
    public var grounds: [Ground]
    public var buildings: [Building?]
    /// Quantas obras de cada tipo estão na mão, na ordem de `Building`.
    public var hand: [Int]
    public var score = 0
    /// Pontos feitos nesta ilha.
    public var islandScore = 0
    public var island = 1
    /// Total de pontos que dá direito ao próximo lote.
    public var goal: Int
    var step: Int
    /// Dois lotes para escolher, quando a meta foi batida.
    public var offer: [Pack] = []
    /// O jogador deu a vila por pronta.
    public var isOver = false
    var random: SeededGenerator

    /// Pontos na ilha que liberam a viagem para a próxima.
    public var sailingScore: Int { 40 + 15 * island }
    public var canSail: Bool { islandScore >= sailingScore }

    public func count(_ building: Building) -> Int { hand[building.rawValue] }
}
