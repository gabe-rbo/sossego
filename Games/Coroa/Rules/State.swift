import SuiteCore

public struct CoroaOptions: Codable, Hashable, Sendable {
    public enum Difficulty: String, Codable, CaseIterable, Sendable {
        case easy, normal, hard

        public var name: String {
            switch self {
            case .easy: "Tranquila"
            case .normal: "Clássica"
            case .hard: "Difícil"
            }
        }

        /// Vida e força dos monstros, em centésimos.
        var life: Int { self == .easy ? 75 : self == .hard ? 125 : 100 }
        var power: Int { self == .easy ? 82 : self == .hard ? 112 : 100 }
    }

    public enum Encounters: String, Codable, CaseIterable, Sendable {
        case few, normal, many

        public var name: String {
            switch self {
            case .few: "Poucos"
            case .normal: "Normais"
            case .many: "Muitos"
            }
        }

        /// Distância entre batalhas, em centésimos.
        var gap: Int { self == .few ? 170 : self == .many ? 65 : 100 }
        /// Com menos batalhas, cada uma ensina mais, para o grupo chegar aos chefes no mesmo nível.
        var lesson: Int { self == .few ? 160 : self == .many ? 75 : 100 }
    }

    public var difficulty: Difficulty
    public var encounters: Encounters
    /// De onde continuar. Sem ela, a aventura começa do início.
    ///
    /// Uma aventura dura horas. A cada mudança de mapa a tela começa uma partida nova a partir daqui, e o
    /// histórico de jogadas, que é refeito ao abrir, continua curto.
    public var journey: Journey?

    public init(difficulty: Difficulty = .normal, encounters: Encounters = .normal, journey: Journey? = nil) {
        self.difficulty = difficulty
        self.encounters = encounters
        self.journey = journey
    }
}

public struct Journey: Codable, Hashable, Sendable {
    public let state: CoroaState
    public init(_ state: CoroaState) { self.state = state }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(state.steps)
        hasher.combine(state.gold)
    }
}

public struct Stack: Codable, Equatable, Sendable {
    public let item: Item
    public internal(set) var count: Int
}

public struct Spot: Codable, Equatable, Sendable {
    public var place: Place
    public var point: GridPoint
}

public struct Message: Codable, Equatable, Sendable {
    enum Next: Codable, Equatable, Sendable {
        case field
        case battle(Monster, GridPoint)
        case ending
    }

    public let speaker: String?
    public let pages: [String]
    var next = Next.field
}

/// Quem atende e o que vende.
public struct Shop: Codable, Equatable, Sendable {
    public let keeper: String
    public let greeting: String
    public let items: [Item]
}

public struct Inn: Codable, Equatable, Sendable {
    public let keeper: String
    public let greeting: String
    public let price: Int
}

public enum Scene: Codable, Equatable, Sendable {
    case field
    case message(Message)
    case shop(Shop)
    case inn(Inn)
    case battle(Battle)
    case ended
}

public struct CoroaState: Codable, Equatable, Sendable {
    public internal(set) var difficulty: CoroaOptions.Difficulty
    public internal(set) var encounters: CoroaOptions.Encounters
    public internal(set) var party: [Hero]
    /// Na ordem de `Item.allCases`, sem pilhas vazias.
    public internal(set) var bag: [Stack]
    public internal(set) var gold: Int
    public internal(set) var spot: Spot
    public internal(set) var facing = GridDirection.down
    /// Baús abertos, chefes vencidos e outros acontecimentos.
    public internal(set) var marks: Set<String> = []
    public internal(set) var towns: [Place] = [.village]
    /// Para onde o grupo volta se cair.
    public internal(set) var haven: Spot
    /// Passos até a próxima batalha.
    var calm: Int
    /// Passos sem monstros que o incenso ainda dá.
    public internal(set) var incense = 0
    public internal(set) var steps = 0
    public internal(set) var battles = 0
    public internal(set) var defeats = 0
    public internal(set) var scene = Scene.field
    var random: SeededGenerator

    public var chart: Chart { Atlas.chart(spot.place) }
    public var battle: Battle? { if case .battle(let battle) = scene { battle } else { nil } }
    public var shards: Int { Mark.shards.count { marks.contains($0) } }
    public func hero(_ kind: HeroKind) -> Hero? { party.first { $0.kind == kind } }
    public func count(_ item: Item) -> Int { bag.first { $0.item == item }?.count ?? 0 }

    mutating func add(_ item: Item, _ count: Int = 1) {
        if let index = bag.firstIndex(where: { $0.item == item }) {
            bag[index].count += count
            if bag[index].count <= 0 { bag.remove(at: index) }
        } else if count > 0 {
            let order = Item.allCases.firstIndex(of: item)!
            let place = bag.firstIndex { Item.allCases.firstIndex(of: $0.item)! > order } ?? bag.count
            bag.insert(Stack(item: item, count: count), at: place)
        }
    }

    // MARK: O que há no mapa

    public func isSolved(_ point: GridPoint) -> Bool { marks.contains(Chart.mark(spot.place, point)) }

    /// A coisa que está de fato numa casa: chefe vencido e amigo que entrou no grupo já não estão.
    public func thing(at point: GridPoint) -> Thing? {
        guard let thing = chart.thing(point) else { return nil }
        switch thing {
        case .boss: return isSolved(point) ? nil : thing
        case .gate: return isGateOpen ? nil : thing
        case .barrier(let needs, _): return needs.allSatisfy(marks.contains) ? nil : thing
        case .person(let person):
            if case .hero(let kind) = person.look, hero(kind) != nil { return nil }
            return thing
        case .passage, .chest, .lever, .spring: return thing
        }
    }

    public var isGateOpen: Bool {
        chart.things.contains { point, thing in
            if case .lever = thing { isSolved(point) } else { false }
        }
    }

    public func isBlocked(_ point: GridPoint) -> Bool {
        guard let tile = chart.tile(point), tile.isWalkable else { return true }
        return switch thing(at: point) {
        case nil, .passage: false
        default: true
        }
    }
}
