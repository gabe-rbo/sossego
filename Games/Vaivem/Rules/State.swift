import ArcadeKit
import SuiteCore

/// Uma casa, com os seus dois carros.
public struct Home: Codable, Equatable, Sendable {
    public let kind: Int
    public let cell: Int
    public let openedAt: Int
}

/// Um comércio, que recebe pedidos e espera um carro da mesma cor para cada um.
public struct Shop: Codable, Equatable, Sendable {
    public let kind: Int
    /// Três casas vizinhas entre si. A primeira é a que toca a entrada.
    public let cells: [Int]
    /// Casa de rua diante da porta. Sempre calçada, de graça.
    public let gate: Int
    /// Lado da entrada que dá na porta.
    public let door: Int
    public let openedAt: Int
    public internal(set) var orders = 0
    /// Pedidos que já têm um carro a caminho.
    public internal(set) var reserved = 0
    /// De 0 a 1. Cheio, a partida acaba.
    public internal(set) var crowding = 0.0
    public internal(set) var servedAt = -1000
    var nextOrder: Int

    public static let capacity = 7
    public var isCrowded: Bool { orders > Self.capacity }
}

public struct Viaduct: Codable, Equatable, Sendable {
    public let a: Int
    public let b: Int
    public var length: Double { Hex.distance(a, b) }
    public func other(than cell: Int) -> Int { cell == a ? b : a }
}

public struct Car: Codable, Equatable, Sendable {
    public enum Task: Codable, Equatable, Sendable {
        case idle
        case going(shop: Int)
        /// Dentro do comércio, até o passo dado.
        case visiting(shop: Int, until: Int)
        case returning(from: Int)
    }

    public let home: Int
    public internal(set) var task: Task = .idle
    /// Casa de rua em que está, ou `nil` se estiver dentro de uma construção.
    public internal(set) var cell: Int?
    /// Lados por onde entrou e vai sair. 6 é o viaduto.
    public internal(set) var entry = 0
    public internal(set) var exit = 0
    /// Viaduto em que está. Nesse caso, `cell` é a casa de onde saiu.
    public internal(set) var viaduct: Int?
    /// Quanto já andou nesta casa, de 0 a 1, ou no viaduto, em casas.
    public internal(set) var travelled = 0.0
    public internal(set) var speed = 0.0
    /// Passos parado.
    public internal(set) var waited = 0
    /// Só sai de casa a partir deste passo.
    var restsUntil = 0

    public static let length = 0.46
    public static let viaductSide = 6
}

/// O que se compra com as entregas.
public enum Purchase: Int, Codable, CaseIterable, Sendable {
    case tiles, roundabout, viaduct

    var basePrice: Int { [10, 16, 30][rawValue] }
    var raise: Int { [2, 6, 14][rawValue] }
}

public struct VaivemState: Codable, Equatable, Sendable {
    public static let kinds = 6
    /// Ladrilhos em cada compra.
    public static let pack = 8
    public static let waterCost = 3

    public let options: VaivemOptions
    public internal(set) var clock = 0
    public internal(set) var homes: [Home] = []
    public internal(set) var shops: [Shop] = []
    public internal(set) var cars: [Car] = []
    /// Lados ligados de cada casa, um bit por lado. Uma casa de morador tem no máximo um.
    public internal(set) var roads = [UInt8](repeating: 0, count: Hex.count)
    /// Se há uma construção em cada casa.
    public internal(set) var isBuilt = [Bool](repeating: false, count: Hex.count)
    public internal(set) var roundabouts: [Int] = []
    public internal(set) var viaducts: [Viaduct] = []
    public internal(set) var tiles: Int
    public internal(set) var spareRoundabouts = 0
    public internal(set) var spareViaducts = 0
    public internal(set) var coins = 0
    public internal(set) var delivered = 0
    /// Pedidos que já surgiram.
    public internal(set) var ordered = 0
    public internal(set) var bought = [Int](repeating: 0, count: Purchase.allCases.count)
    /// Largura visível, em casas.
    public internal(set) var viewWidth = 14.0
    /// Muda quando as ruas mudam.
    public internal(set) var revision = 0
    var nextOpening = 0
    /// Construções já decididas, para um comércio novo vir com as suas casas.
    var queue: [Opening] = []
    var random: SeededGenerator
    public internal(set) var closedShop: Int?
    var atlas = Atlas()

    struct Opening: Codable, Equatable {
        var kind: Int
        var isShop: Bool
    }

    public var region: Region { Region.all[options.region] }
    public var viewHeight: Double { viewWidth * Hex.height / Hex.width }
    public var seconds: Int { clock / 60 }
    public var medals: Int { options.pace.medals.filter { delivered >= $0 }.count }

    public func price(of item: Purchase) -> Int { item.basePrice + item.raise * bought[item.rawValue] }

    // MARK: Ruas

    public func isLinked(_ cell: Int, _ side: Int) -> Bool { roads[cell] >> side & 1 == 1 }
    /// Se há rua, e não uma construção.
    public func isPaved(_ cell: Int) -> Bool { roads[cell] != 0 && !isBuilt[cell] }
    public func isGate(_ cell: Int) -> Bool { shops.contains { $0.gate == cell } }
    public func home(at cell: Int) -> Int? { isBuilt[cell] ? homes.firstIndex { $0.cell == cell } : nil }
    public func shop(at cell: Int) -> Int? { isBuilt[cell] ? shops.firstIndex { $0.cells.contains(cell) } : nil }
    public func viaduct(at cell: Int) -> Int? { viaducts.firstIndex { $0.a == cell || $0.b == cell } }

    /// Quantas ruas se encontram na casa.
    public func degree(_ cell: Int) -> Int { roads[cell].nonzeroBitCount + (viaduct(at: cell) == nil ? 0 : 1) }

    /// Ladrilhos para calçar uma casa ainda sem rua.
    public func paving(_ cell: Int) -> Int { region.ground[cell] == .water ? Self.waterCost : 1 }
}
