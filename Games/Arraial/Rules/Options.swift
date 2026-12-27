import SuiteCore

public enum Difficulty: String, CaseIterable, Codable, Sendable {
    case easy, normal, hard

    public var name: String {
        switch self {
        case .easy: "Fácil"
        case .normal: "Normal"
        case .hard: "Difícil"
        }
    }

    var healthScale: Double {
        switch self {
        case .easy: 0.72
        case .normal: 1
        case .hard: 1.25
        }
    }

    var goldScale: Double {
        switch self {
        case .easy: 1.15
        case .normal: 1
        case .hard: 0.95
        }
    }
}

/// Melhorias permanentes, compradas com estrelas. Cada trilha tem três graus, que custam 1, 2 e 3 estrelas.
public struct Talents: Codable, Hashable, Sendable {
    public enum Track: String, CaseIterable, Codable, Sendable {
        case watch, barracks, healer, mortar, storm, militia
    }

    public static let maxGrade = 3
    public private(set) var grades: [Int]

    public init() { grades = Array(repeating: 0, count: Track.allCases.count) }

    public subscript(_ track: Track) -> Int {
        get { grades[Self.position(track)] }
        set { grades[Self.position(track)] = min(max(newValue, 0), Self.maxGrade) }
    }

    /// Estrelas gastas até agora.
    public var cost: Int { grades.reduce(0) { $0 + $1 * ($1 + 1) / 2 } }

    /// Preço do próximo grau, ou `nil` se a trilha está completa.
    public func price(_ track: Track) -> Int? { self[track] < Self.maxGrade ? self[track] + 1 : nil }

    private static func position(_ track: Track) -> Int { Track.allCases.firstIndex(of: track)! }
}

public struct ArraialOptions: Codable, Hashable, Sendable {
    /// Posição em `Stage.all`.
    public var stage: Int
    public var difficulty: Difficulty
    public var hero: HeroKind
    public var talents: Talents

    public init(
        stage: Int = 0, difficulty: Difficulty = .normal, hero: HeroKind = .caipora, talents: Talents = Talents()
    ) {
        self.stage = stage
        self.difficulty = difficulty
        self.hero = hero
        self.talents = talents
    }
}

/// O que o jogador já conquistou na campanha. Fica fora da partida, junto das opções guardadas.
public struct CampaignProgress: Codable, Equatable, Sendable {
    /// Melhor número de estrelas em cada fase, em qualquer dificuldade.
    public private(set) var stars: [Int]
    /// Fases vencidas no Difícil, que valem uma estrela a mais.
    public private(set) var medals: [Bool]
    public var talents = Talents()
    public var hero = HeroKind.caipora
    public var difficulty = Difficulty.normal

    public init() {
        stars = Array(repeating: 0, count: Stage.all.count)
        medals = Array(repeating: false, count: Stage.all.count)
    }

    public var earned: Int { stars.reduce(0, +) + medals.count { $0 } }
    public static var maximum: Int { Stage.all.count * 4 }
    /// Estrelas ainda não gastas em melhorias.
    public var available: Int { earned - talents.cost }

    public func isUnlocked(_ stage: Int) -> Bool { stage == 0 || stars[stage - 1] > 0 }
    /// A fase mais avançada que dá para jogar.
    public var frontier: Int { Stage.all.indices.last { isUnlocked($0) } ?? 0 }

    public func canAfford(_ track: Talents.Track) -> Bool {
        talents.price(track).map { $0 <= available } ?? false
    }

    public mutating func buy(_ track: Talents.Track) {
        if canAfford(track) { talents[track] += 1 }
    }

    /// Devolve todas as estrelas gastas, para distribuir de outro jeito.
    public mutating func resetTalents() { talents = Talents() }

    /// Guarda o resultado de uma vitória. Devolve quantas estrelas novas ela rendeu.
    @discardableResult
    public mutating func record(stage: Int, difficulty: Difficulty, lives: Int) -> Int {
        let before = earned
        stars[stage] = max(stars[stage], ArraialState.stars(lives: lives))
        if difficulty == .hard, lives > 0 { medals[stage] = true }
        return earned - before
    }

    public func options(for stage: Int) -> ArraialOptions {
        ArraialOptions(stage: stage, difficulty: difficulty, hero: hero, talents: talents)
    }
}

extension Talents.Track {
    public var name: String {
        switch self {
        case .watch: "Atalaia"
        case .barracks: "Quartel"
        case .healer: "Benzedeira"
        case .mortar: "Bombarda"
        case .storm: "Temporal"
        case .militia: "Mutirão"
        }
    }

    /// O que cada grau dá.
    public var note: String {
        switch self {
        case .watch, .healer, .mortar: "8% mais dano por grau. No terceiro, também mais alcance."
        case .barracks: "8% mais vida e dano para a guarda por grau."
        case .storm: "20% mais dano por grau."
        case .militia: "25% mais vida e dano por grau. No terceiro, vem mais um vizinho."
        }
    }
}
