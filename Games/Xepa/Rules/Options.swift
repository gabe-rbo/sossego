import DefenseKit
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

    public var note: String {
        switch self {
        case .easy: "Menos bichados, e eles batem fraco."
        case .normal: "Aperta bastante depois do meio da feira."
        case .hard: "Multidões. Vá com a barraca bem equipada."
        }
    }

    var health: Double { [0.8, 1, 1.4][index] }
    var damage: Double { [0.6, 1, 1.45][index] }
    var crowd: Double { [0.8, 1, 1.2][index] }
    /// Multiplica os trocados do fim.
    public var pay: Double { [0.8, 1, 1.5][index] }
    private var index: Int { Self.allCases.firstIndex(of: self)! }
}

public enum Mode: String, CaseIterable, Codable, Sendable {
    /// Dez minutos e o chefe.
    case classic
    /// Depois do chefe a feira continua, cada vez pior.
    case endless

    public var name: String { self == .classic ? "Até o chefe" : "Sem fim" }
    public var note: String {
        self == .classic ? "Aguente dez minutos e derrube a Jacona." : "A feira não acaba. Até onde você vai?"
    }
}

/// Onde a feira acontece.
public enum Venue: String, CaseIterable, Codable, Sendable {
    case square, alley, shed

    public var name: String {
        switch self {
        case .square: "Praça"
        case .alley: "Beco"
        case .shed: "Galpão"
        }
    }

    public var note: String {
        switch self {
        case .square: "Espaço aberto para todos os lados."
        case .alley: "Comprido e estreito: eles vêm pelas pontas."
        case .shed: "Fechado por quatro paredes, e mais cheio."
        }
    }

    /// Meia largura e meia altura do lugar. `nil` não tem fim.
    public var bounds: (x: Double?, y: Double?) {
        switch self {
        case .square: (nil, nil)
        case .alley: (nil, 8)
        case .shed: (24, 17)
        }
    }

    var health: Double { [1, 1.1, 1.2][index] }
    var crowd: Double { [1, 0.7, 1.1][index] }
    public var pay: Double { [1, 1.25, 1.5][index] }
    private var index: Int { Self.allCases.firstIndex(of: self)! }

    func clamped(_ place: Place, margin: Double) -> Place {
        var place = place
        if let x = bounds.x { place.x = min(max(place.x, margin - x), x - margin) }
        if let y = bounds.y { place.y = min(max(place.y, margin - y), y - margin) }
        return place
    }

    func contains(_ place: Place) -> Bool { clamped(place, margin: 0.4) == place }
}

public enum HeroKind: String, CaseIterable, Codable, Sendable {
    case nair, tiao, juca, bibi

    public var name: String {
        switch self {
        case .nair: "Nair"
        case .tiao: "Tião"
        case .juca: "Juca"
        case .bibi: "Bibi"
        }
    }

    public var note: String {
        switch self {
        case .nair: "Verdureira de braço forte. Começa com Tomates."
        case .tiao: "Vende coco há trinta anos. Lento e difícil de derrubar."
        case .juca: "Pasteleiro. Tudo o que ele faz pega uma área maior."
        case .bibi: "Varre a rua correndo. Rápida, sortuda e frágil."
        }
    }

    public var arm: Arm {
        switch self {
        case .nair: .tomato
        case .tiao: .coconut
        case .juca: .oil
        case .bibi: .broom
        }
    }

    /// Trocados para chamar para a barraca. Zero já vem junto.
    public var price: Int {
        switch self {
        case .nair, .tiao: 0
        case .juca: 150
        case .bibi: 300
        }
    }
}

/// Melhorias compradas entre as partidas. Valem para todos.
public enum Talent: String, CaseIterable, Codable, Sendable {
    case breath, muscle, legs, reach, custom, till, swap, credit

    public var name: String {
        switch self {
        case .breath: "Fôlego"
        case .muscle: "Muque"
        case .legs: "Pernas"
        case .reach: "Olho vivo"
        case .custom: "Freguesia"
        case .till: "Caixa"
        case .swap: "Pechincha"
        case .credit: "Fiado"
        }
    }

    public var note: String {
        switch self {
        case .breath: "Mais 10% de vida"
        case .muscle: "Mais 6% de força"
        case .legs: "Mais 4% de velocidade"
        case .reach: "Pega sementes de mais longe"
        case .custom: "Mais 6% de experiência"
        case .till: "Mais 15% de trocados"
        case .swap: "Mais uma troca de ofertas"
        case .credit: "Levanta uma vez ao cair"
        }
    }

    public var symbol: String {
        switch self {
        case .breath: "heart.fill"
        case .muscle: "dumbbell.fill"
        case .legs: "figure.run"
        case .reach: "eye.fill"
        case .custom: "person.2.fill"
        case .till: "banknote.fill"
        case .swap: "arrow.triangle.2.circlepath"
        case .credit: "arrow.uturn.up"
        }
    }

    public var topLevel: Int {
        switch self {
        case .breath, .muscle: 5
        case .custom, .till, .swap: 3
        case .legs, .reach: 2
        case .credit: 1
        }
    }

    /// Trocados do nível `level`, contado a partir de 1.
    public func price(level: Int) -> Int {
        let base = switch self {
        case .breath, .muscle: 40
        case .custom, .till: 50
        case .legs, .reach: 60
        case .swap: 40
        case .credit: 300
        }
        return base * level * (level + 1) / 2
    }
}

public struct XepaOptions: Codable, Hashable, Sendable {
    public var hero: HeroKind
    public var venue: Venue
    public var difficulty: Difficulty
    public var mode: Mode
    /// Nível de cada melhoria, na ordem de `Talent.allCases`.
    public var talents: [Int]

    public init(
        hero: HeroKind = .nair, venue: Venue = .square, difficulty: Difficulty = .normal, mode: Mode = .classic,
        talents: [Int] = Array(repeating: 0, count: Talent.allCases.count)
    ) {
        self.hero = hero
        self.venue = venue
        self.difficulty = difficulty
        self.mode = mode
        self.talents = talents
    }

    public func level(of talent: Talent) -> Int {
        let index = Talent.allCases.firstIndex(of: talent)!
        return talents.indices.contains(index) ? min(max(talents[index], 0), talent.topLevel) : 0
    }

    public var recordMode: String { "\(venue.rawValue)-\(difficulty.rawValue)-\(mode.rawValue)" }
}

/// O que fica guardado entre as partidas.
public struct StallProgress: Codable, Equatable, Sendable {
    public private(set) var coins = 0
    public private(set) var talents = Array(repeating: 0, count: Talent.allCases.count)
    public private(set) var heroes: [HeroKind] = HeroKind.allCases.filter { $0.price == 0 }
    public private(set) var venues: [Venue] = [.square]
    /// Lugares em que a Jacona já caiu.
    public private(set) var cleared: [String] = []
    public private(set) var runs = 0

    public init(coins: Int = 0) { self.coins = coins }

    /// Minutos para abrir o próximo lugar. Vencer não é preciso.
    public static let minutesToUnlock = 7

    public func level(of talent: Talent) -> Int { talents[Talent.allCases.firstIndex(of: talent)!] }

    public func price(of talent: Talent) -> Int? {
        let level = level(of: talent)
        return level < talent.topLevel ? talent.price(level: level + 1) : nil
    }

    @discardableResult public mutating func buy(_ talent: Talent) -> Bool {
        guard let price = price(of: talent), coins >= price else { return false }
        coins -= price
        talents[Talent.allCases.firstIndex(of: talent)!] += 1
        return true
    }

    @discardableResult public mutating func hire(_ hero: HeroKind) -> Bool {
        guard !heroes.contains(hero), coins >= hero.price else { return false }
        coins -= hero.price
        heroes.append(hero)
        return true
    }

    /// Devolve tudo o que foi gasto em melhorias, para tentar outra combinação.
    public mutating func refundTalents() {
        for (index, talent) in Talent.allCases.enumerated() where talents[index] > 0 {
            coins += (1...talents[index]).reduce(0) { $0 + talent.price(level: $1) }
            talents[index] = 0
        }
    }

    /// Guarda o resultado de uma partida. Devolve o lugar que ela abriu, se abriu.
    @discardableResult public mutating func record(_ state: XepaState) -> Venue? {
        runs += 1
        coins += state.payout
        let key = "\(state.options.venue.rawValue)-\(state.options.difficulty.rawValue)"
        if state.hasBeatenBoss, !cleared.contains(key) { cleared.append(key) }
        guard state.seconds >= Self.minutesToUnlock * 60,
              let next = Venue.allCases.drop(while: { $0 != state.options.venue }).dropFirst().first,
              !venues.contains(next) else { return nil }
        venues.append(next)
        return next
    }
}
