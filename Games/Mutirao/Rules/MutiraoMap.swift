import SuiteCore

/// Uma das quatro doenças. Cada cidade é do território de uma.
public enum Disease: Int, CaseIterable, Codable, Hashable, Sendable {
    case green, yellow, purple, blue
}

/// Uma cidade do mapa. A numeração faz parte das partidas salvas.
public struct City: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let count = 48
    public static let all = (0..<count).map(City.init)
    /// Onde todos começam.
    public static let start = City(rawValue: 32)

    public var disease: Disease { Disease(rawValue: rawValue / 12)! }
    public var name: String { Atlas.names[rawValue] }
    /// O nome para o mapa apertado: "P. Alegre".
    public var shortName: String {
        let parts = name.split(separator: " ")
        return parts.count == 2 ? "\(parts[0].prefix(1)). \(parts[1])" : name
    }
    public var neighbors: [City] { Atlas.neighbors[rawValue] }
    /// Posição no mapa, de 0 a 1 em cada eixo. É um esquema, não uma projeção.
    public var position: (x: Double, y: Double) {
        let point = Atlas.points[rawValue]
        return (Double(point.0) / 100, Double(point.1) / 122)
    }

    /// Quantas ligações separam duas cidades por terra ou água.
    public func distance(to other: City) -> Int { Int(Atlas.distances[rawValue * City.count + other.rawValue]) }
}

public enum Atlas {
    static let names = [
        "Boa Vista", "Manaus", "Tefé", "Tabatinga", "Rio Branco", "Porto Velho",
        "Santarém", "Macapá", "Belém", "Altamira", "Marabá", "Palmas",
        "São Luís", "Teresina", "Fortaleza", "Natal", "Recife", "Juazeiro",
        "Maceió", "Aracaju", "Salvador", "Barreiras", "Balsas", "Ilhéus",
        "Juína", "Sinop", "Cuiabá", "Corumbá", "Campo Grande", "Dourados",
        "Rio Verde", "Goiânia", "Brasília", "Uberlândia", "Montes Claros", "Belo Horizonte",
        "Vitória", "Rio", "São Paulo", "Santos", "Bauru", "Londrina",
        "Curitiba", "Foz", "Chapecó", "Floripa", "Porto Alegre", "Santa Maria",
    ]

    static let points = [
        (25, 5), (28, 20), (14, 20), (4, 27), (7, 43), (20, 37),
        (42, 16), (54, 6), (65, 13), (53, 25), (59, 30), (64, 40),
        (74, 13), (79, 27), (90, 16), (95, 25), (95, 40), (86, 38),
        (99, 53), (91, 59), (83, 65), (72, 52), (73, 37), (87, 77),
        (25, 49), (41, 42), (35, 56), (24, 67), (45, 65), (39, 82),
        (53, 54), (61, 63), (58, 44), (53, 72), (68, 65), (66, 78),
        (82, 87), (74, 92), (60, 85), (66, 100), (53, 86), (48, 94),
        (60, 102), (37, 97), (45, 107), (63, 115), (50, 118), (36, 113),
    ]

    /// Estradas, rios e rotas de barco.
    public static let links: [(City, City)] = [
        (0, 1), (0, 2), (0, 6), (1, 2), (1, 5), (1, 6), (2, 3), (2, 5), (3, 4), (4, 5), (4, 24), (5, 24), (5, 25),
        (6, 7), (6, 9), (6, 25), (7, 8), (8, 9), (8, 10), (8, 12), (9, 10), (9, 25), (10, 11), (10, 12), (10, 22),
        (11, 21), (11, 22), (11, 25), (11, 32),
        (12, 13), (12, 14), (13, 14), (13, 17), (13, 22), (14, 15), (14, 17), (15, 16), (16, 17), (16, 18), (17, 18), (17, 21),
        (18, 19), (19, 20), (17, 19), (20, 21), (20, 23), (20, 34), (21, 22), (21, 32), (21, 34), (23, 34), (23, 36),
        (24, 25), (24, 26), (25, 26), (26, 27), (26, 28), (26, 30), (27, 28), (28, 29), (28, 30), (28, 40), (29, 41), (29, 43),
        (30, 31), (30, 33), (31, 32), (31, 33), (32, 34), (34, 35), (33, 35), (33, 40), (35, 36), (35, 37), (35, 38),
        (36, 37), (37, 38), (37, 39), (38, 39), (38, 40), (38, 42), (40, 41), (41, 42), (41, 43), (39, 42), (42, 45), (42, 44),
        (43, 44), (43, 47), (44, 46), (44, 47), (45, 46), (46, 47),
    ].map { (City(rawValue: $0.0), City(rawValue: $0.1)) }

    static let neighbors: [[City]] = City.all.map { city in
        links.compactMap { $0.0 == city ? $0.1 : $0.1 == city ? $0.0 : nil }.sorted { $0.rawValue < $1.rawValue }
    }

    static let distances: [UInt8] = City.all.flatMap { start in
        var found = Array(repeating: UInt8.max, count: City.count), edge = [start]
        found[start.rawValue] = 0
        while !edge.isEmpty {
            edge = edge.flatMap { city in
                neighbors[city.rawValue].filter { next in
                    guard found[next.rawValue] == .max else { return false }
                    found[next.rawValue] = found[city.rawValue] + 1
                    return true
                }
            }
        }
        return found
    }
}
