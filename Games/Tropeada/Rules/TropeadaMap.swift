/// O mapa do jogo: uma região inventada, com vilas, trilhas e encomendas nossas.
public enum TropeadaMap {
    public struct Town: Sendable {
        public let name: String
        /// Lugar no mapa, em um plano de 100 de largura por 64 de altura.
        public let x: Double, y: Double
    }

    public struct Trail: Sendable {
        public let from: Int, to: Int
        /// Quantas mulas, e quantas cargas, ela pede. De 1 a 5.
        public let length: Int
        /// A carga pedida, ou `nil` se aceita qualquer uma, desde que todas iguais.
        public let cargo: Int?
        /// A outra trilha entre as mesmas vilas, se houver.
        public let twin: Int?

        public func other(_ town: Int) -> Int { town == from ? to : from }
    }

    /// Uma encomenda: ligar duas vilas com as suas trilhas.
    public struct Order: Sendable {
        public let from: Int, to: Int
        /// O que vale se cumprida, e o que custa se não: a menor distância entre as vilas.
        public let points: Int
        /// As de viagem longa, das quais cada um recebe uma no começo.
        public var isLong: Bool { points >= 12 }
    }

    public static let size = (width: 100.0, height: 64.0)
    /// Pontos por trilha aberta, pelo comprimento.
    public static let trailPoints = [0, 1, 3, 5, 8, 12]
    public static let cargoNames = ["Sal", "Milho", "Charque", "Mate", "Anil", "Feijão"]

    public static let towns: [Town] = [
        .init(name: "Porto Manso", x: 6, y: 57),
        .init(name: "Barra do Sal", x: 17, y: 60),
        .init(name: "Três Cruzes", x: 15, y: 45),
        .init(name: "Pedra Alta", x: 5, y: 31),
        .init(name: "Olho d'Água", x: 19, y: 30),
        .init(name: "Serra Fria", x: 6, y: 8),
        .init(name: "Boqueirão", x: 27, y: 13),
        .init(name: "Capão do Meio", x: 33, y: 39),
        .init(name: "Vila das Flores", x: 37, y: 54),
        .init(name: "Morro Azul", x: 40, y: 24),
        .init(name: "Pouso Frio", x: 47, y: 6),
        .init(name: "Lagoa Seca", x: 47, y: 43),
        .init(name: "Estiva", x: 58, y: 59),
        .init(name: "Mato Dentro", x: 55, y: 28),
        .init(name: "Sete Voltas", x: 61, y: 13),
        .init(name: "Ponte Velha", x: 66, y: 40),
        .init(name: "Vargem Alegre", x: 73, y: 52),
        .init(name: "Arraial Novo", x: 74, y: 24),
        .init(name: "Invernada", x: 80, y: 6),
        .init(name: "Ribeirão Fundo", x: 84, y: 39),
        .init(name: "Passo da Anta", x: 85, y: 59),
        .init(name: "Cachoeirinha", x: 88, y: 22),
        .init(name: "Rancho Grande", x: 95, y: 9),
        .init(name: "Ponta da Areia", x: 95, y: 50),
    ]

    public static let trails: [Trail] = raw.indices.map { index in
        let (from, to, length, cargo) = raw[index]
        let twin = raw.indices.first { $0 != index && raw[$0].0 == from && raw[$0].1 == to }
        return Trail(from: from, to: to, length: length, cargo: cargo == 6 ? nil : cargo, twin: twin)
    }

    public static let orders: [Order] = rawOrders.map { Order(from: $0.0, to: $0.1, points: $0.2) }

    /// Trilhas que saem de cada vila.
    public static let trailsByTown: [[Int]] = towns.indices.map { town in
        trails.indices.filter { trails[$0].from == town || trails[$0].to == town }
    }

    /// De, para, comprimento e carga; 6 é qualquer uma.
    private static let raw: [(Int, Int, Int, Int)] = [
        (0, 1, 1, 1), (0, 2, 2, 5), (0, 2, 2, 3), (0, 3, 5, 0), (1, 2, 2, 6), (1, 8, 3, 6),
        (2, 3, 3, 4), (2, 4, 2, 1), (2, 4, 2, 6), (2, 7, 3, 0), (2, 8, 5, 2), (3, 4, 1, 6),
        (3, 5, 5, 1), (4, 5, 5, 4), (4, 6, 3, 0), (4, 7, 3, 2), (4, 7, 3, 5), (4, 9, 5, 3),
        (5, 6, 4, 3), (6, 9, 3, 6), (6, 10, 3, 5), (6, 10, 3, 1), (7, 8, 2, 3), (7, 8, 2, 6),
        (7, 9, 3, 4), (7, 11, 1, 6), (8, 11, 2, 4), (8, 11, 2, 0), (8, 12, 5, 5), (9, 10, 3, 0),
        (9, 11, 3, 2), (9, 13, 2, 6), (9, 13, 2, 5), (10, 13, 5, 4), (10, 14, 2, 2), (11, 12, 3, 3),
        (11, 13, 3, 0), (11, 15, 3, 6), (11, 15, 3, 1), (12, 15, 3, 2), (12, 16, 3, 6), (13, 14, 1, 6),
        (13, 15, 2, 3), (13, 17, 3, 2), (13, 17, 3, 1), (14, 17, 3, 3), (14, 17, 3, 4), (14, 18, 4, 6),
        (15, 16, 2, 0), (15, 16, 2, 5), (15, 17, 3, 6), (15, 19, 3, 6), (16, 19, 3, 6), (16, 20, 1, 4),
        (17, 18, 3, 6), (17, 19, 3, 5), (17, 21, 1, 0), (18, 21, 3, 5), (18, 22, 2, 0), (19, 20, 3, 3),
        (19, 21, 4, 1), (19, 23, 2, 4), (19, 23, 2, 2), (20, 23, 2, 1), (21, 22, 2, 2),
    ]

    private static let rawOrders: [(Int, Int, Int)] = [
        (5, 12, 12), (0, 17, 12), (3, 21, 12), (2, 22, 13), (3, 23, 13), (1, 18, 13), (0, 18, 14), (5, 22, 15),
        (7, 13, 4), (12, 20, 4), (9, 17, 5), (13, 20, 5), (6, 13, 5), (4, 8, 5), (2, 9, 6), (11, 17, 6),
        (19, 22, 6), (10, 11, 6), (10, 18, 6), (11, 19, 6), (10, 21, 6), (8, 16, 7), (9, 18, 7), (7, 19, 7),
        (4, 15, 7), (3, 12, 8), (4, 14, 8), (8, 17, 8), (14, 23, 8), (1, 5, 9), (3, 14, 9), (6, 16, 9),
        (0, 15, 9), (6, 21, 9), (1, 16, 10), (2, 19, 10),
    ]
}
