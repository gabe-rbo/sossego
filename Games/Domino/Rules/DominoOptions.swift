import SuiteCore

/// Tudo o que se escolhe antes de jogar. Cada regra em que as mesas divergem é um campo.
public struct DominoOptions: Codable, Hashable, Sendable {
    public enum Table: String, CaseIterable, Codable, Sendable {
        case pairs, duel

        public var name: String { self == .duel ? "Um contra um" : "Em duplas" }
        public var seatCount: Int { self == .duel ? 2 : 4 }
    }

    public enum Scoring: String, CaseIterable, Codable, Sendable {
        /// Conforme a batida: simples, carroça, lá e lô ou cruzada.
        case strikes
        /// A soma das peças que sobraram com os adversários.
        case pips

        public var name: String { self == .strikes ? "Pela batida" : "Pela soma das peças" }
    }

    public enum Length: String, CaseIterable, Codable, Sendable {
        case short, normal, long
    }

    /// O que faz quem não tem peça que sirva. Só há monte no um contra um.
    public enum Stock: String, CaseIterable, Codable, Sendable {
        case drawUntilFits, drawOne, pass

        public var name: String {
            switch self {
            case .drawUntilFits: "Compra até servir"
            case .drawOne: "Compra uma peça"
            case .pass: "Passa a vez"
            }
        }
    }

    /// Quem abre da segunda rodada em diante.
    public enum Opener: String, CaseIterable, Codable, Sendable {
        case winner, highestDouble

        public var name: String { self == .winner ? "Quem venceu, com qualquer peça" : "Quem tem a maior carroça" }
    }

    /// Como se decide um jogo trancado em duplas.
    public enum BlockedCount: String, CaseIterable, Codable, Sendable {
        case team, player

        public var name: String { self == .team ? "Pela soma da dupla" : "Pela menor mão" }
    }

    public enum BlockedTie: String, CaseIterable, Codable, Sendable {
        case nobody, lockerLoses

        public var name: String { self == .nobody ? "Ninguém marca" : "Perde quem trancou" }
    }

    // Não são regras: as variantes prontas preservam estes dois.
    public var table: Table
    public var level: ComputerLevel

    public var scoring: Scoring
    public var length: Length
    public var stock: Stock
    public var opener: Opener
    public var blockedCount: BlockedCount
    public var blockedTie: BlockedTie

    public init(
        table: Table = .pairs, level: ComputerLevel = .casual, scoring: Scoring = .strikes, length: Length = .normal,
        stock: Stock = .drawUntilFits, opener: Opener = .winner, blockedCount: BlockedCount = .team,
        blockedTie: BlockedTie = .nobody
    ) {
        self.table = table
        self.level = level
        self.scoring = scoring
        self.length = length
        self.stock = stock
        self.opener = opener
        self.blockedCount = blockedCount
        self.blockedTie = blockedTie
    }

    public static let handSize = 7
    public var seatCount: Int { table.seatCount }
    /// Os lados são os lugares pares e os ímpares, tanto em duplas como um contra um.
    public func team(of seat: Int) -> Int { seat % 2 }

    /// Pontos para vencer a partida.
    public var target: Int { Self.target(scoring, length) }

    public static func target(_ scoring: Scoring, _ length: Length) -> Int {
        switch (scoring, length) {
        case (.strikes, .short): 3
        case (.strikes, .normal): 6
        case (.strikes, .long): 10
        case (.pips, .short): 50
        case (.pips, .normal): 100
        case (.pips, .long): 200
        }
    }

    /// Se há de onde comprar.
    var canDraw: Bool { table == .duel && stock != .pass }
}
