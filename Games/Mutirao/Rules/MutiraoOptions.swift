import SuiteCore

/// O ofício de quem joga: o que ele faz melhor que os outros. A ordem faz parte das partidas salvas.
public enum Role: Int, CaseIterable, Codable, Hashable, Sendable {
    /// Trata todos os casos de uma doença de uma vez, e com a cura achada nem gasta ação.
    case nurse
    /// Acha a cura com uma carta a menos.
    case researcher
    /// Dá qualquer carta a quem está na mesma cidade.
    case teacher
    /// Ergue postos sem gastar carta.
    case builder
    /// Nenhum caso novo na cidade em que está e nas vizinhas.
    case inspector
    /// Anda duas ligações com uma ação.
    case driver
    /// Voa a qualquer cidade com uma carta qualquer.
    case pilot
}

/// Cartas de ajuda: não gastam ação.
public enum Aid: Int, CaseIterable, Codable, Hashable, Sendable {
    /// Leva a sua peça a qualquer cidade.
    case ride
    /// Pula o próximo contágio.
    case calm
    /// Ergue um posto em qualquer cidade.
    case grant
    /// Tira do jogo uma carta do descarte de contágio.
    case vaccine
    /// Mais duas ações nesta vez.
    case shift
}

/// Uma carta do monte dos jogadores: 0 a 47 são cidades, 48 a 52 são ajudas. A epidemia só existe dentro do monte.
public struct Card: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public init(_ city: City) { rawValue = city.rawValue }
    public init(_ aid: Aid) { rawValue = City.count + aid.rawValue }

    public static let epidemic = Card(rawValue: 99)

    public var city: City? { rawValue < City.count ? City(rawValue: rawValue) : nil }
    public var aid: Aid? { Aid(rawValue: rawValue - City.count) }
    public var disease: Disease? { city?.disease }
}

public struct MutiraoOptions: Codable, Hashable, Sendable {
    public enum Partners: String, Codable, CaseIterable, Sendable {
        case computer
        /// Uma pessoa joga por todos.
        case person
    }

    public static let playerRange = 2...4

    public var players = 3
    /// Quantas epidemias há no monte.
    public var level = ComputerLevel.casual
    public var partners = Partners.computer
    /// O ofício do lugar 0. Sem escolha, é sorteado como os outros.
    public var role: Role?
    /// Quantas das cinco cartas de ajuda entram, sorteadas.
    public var aids = 5
    /// Cartas da mesma cor para achar uma cura.
    public var cardsToCure = 5

    public init(players: Int = 3, level: ComputerLevel = .casual, partners: Partners = .computer, role: Role? = nil) {
        self.players = players
        self.level = level
        self.partners = partners
        self.role = role
    }

    public var epidemics: Int { 3 + ComputerLevel.allCases.firstIndex(of: level)! }

    var isValid: Bool { Self.playerRange.contains(players) && (0...Aid.allCases.count).contains(aids) && (4...5).contains(cardsToCure) }
}
