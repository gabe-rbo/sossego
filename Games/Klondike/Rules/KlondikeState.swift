import CardCore

extension KlondikeRules {
    public static let columnCount = 7

    /// Quantas cartas saem do monte de cada vez.
    public enum DrawCount: Int, CaseIterable, Codable, Sendable {
        case one = 1, three = 3
    }

    /// Total de passagens pelo monte, contando a primeira.
    public enum PassLimit: String, CaseIterable, Codable, Sendable {
        case unlimited, one, three

        /// `nil` quando não há limite.
        public var maximum: Int? {
            switch self {
            case .unlimited: nil
            case .one: 1
            case .three: 3
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var draw: DrawCount
        public var passLimit: PassLimit

        public init(draw: DrawCount = .one, passLimit: PassLimit = .unlimited) {
            self.draw = draw
            self.passLimit = passLimit
        }
    }

    /// Um lugar da mesa.
    public enum Pile: Hashable, Codable, Sendable {
        case stock, waste
        case foundation(Suit)
        /// Coluna de 0 a 6.
        case tableau(Int)

        var isValid: Bool {
            if case let .tableau(index) = self { return (0..<KlondikeRules.columnCount).contains(index) }
            return true
        }
    }

    public enum Move: Codable, Hashable, Sendable {
        case draw
        case recycle
        /// Leva as `count` cartas do topo de `from` para `to`.
        case move(from: Pile, to: Pile, count: Int)
    }

    public struct Column: Codable, Equatable, Sendable {
        public internal(set) var faceDown: [Card]
        public internal(set) var faceUp: [Card]

        public init(faceDown: [Card] = [], faceUp: [Card] = []) {
            self.faceDown = faceDown
            self.faceUp = faceUp
        }

        public var isEmpty: Bool { faceDown.isEmpty && faceUp.isEmpty }
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: Options
        public internal(set) var stock: [Card]
        public internal(set) var waste: [Card]
        /// Indexadas por `Suit.rawValue`, do ás para cima.
        public internal(set) var foundations: [[Card]]
        public internal(set) var tableau: [Column]
        /// Passagens pelo monte já iniciadas. Começa em 1.
        public internal(set) var passesUsed: Int

        /// Monta uma posição qualquer, ou devolve `nil` se ela for impossível.
        public init?(
            options: Options = Options(), stock: [Card] = [], waste: [Card] = [],
            foundations: [[Card]] = [[], [], [], []], tableau: [Column], passesUsed: Int = 1
        ) {
            self.options = options
            self.stock = stock
            self.waste = waste
            self.foundations = foundations
            self.tableau = tableau
            self.passesUsed = passesUsed
            guard isValid else { return nil }
        }

        init(dealing options: Options, stock: [Card], tableau: [Column]) {
            self.options = options
            self.stock = stock
            self.tableau = tableau
            waste = []
            foundations = [[], [], [], []]
            passesUsed = 1
        }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            options = try values.decode(Options.self, forKey: .options)
            stock = try values.decode([Card].self, forKey: .stock)
            waste = try values.decode([Card].self, forKey: .waste)
            foundations = try values.decode([[Card]].self, forKey: .foundations)
            tableau = try values.decode([Column].self, forKey: .tableau)
            passesUsed = try values.decode(Int.self, forKey: .passesUsed)
            guard isValid else {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: decoder.codingPath, debugDescription: "Posição de paciência impossível"))
            }
        }

        public func foundation(_ suit: Suit) -> [Card] { foundations[suit.rawValue] }

        /// As cartas de uma pilha, com o topo no fim. Nas colunas, só as viradas para cima.
        public func cards(in pile: Pile) -> [Card] {
            switch pile {
            case .stock: stock
            case .waste: waste
            case let .foundation(suit): foundation(suit)
            case let .tableau(index): tableau.indices.contains(index) ? tableau[index].faceUp : []
            }
        }

        private var isValid: Bool {
            guard foundations.count == Suit.allCases.count, tableau.count == KlondikeRules.columnCount,
                  passesUsed >= 1, passesUsed <= options.passLimit.maximum ?? .max
            else { return false }
            let all = stock + waste + foundations.flatMap { $0 } + tableau.flatMap { $0.faceDown + $0.faceUp }
            guard all.count == 52, Set(all) == Set([Card].decks()) else { return false }
            let ordered = Suit.allCases.allSatisfy { suit in
                foundation(suit) == Rank.allCases.prefix(foundation(suit).count).map { Card($0, suit) }
            }
            return ordered && tableau.allSatisfy { column in
                (column.faceDown.isEmpty || !column.faceUp.isEmpty)
                    && zip(column.faceUp.dropFirst(), column.faceUp).allSatisfy { KlondikeRules.canStack($0, on: $1) }
            }
        }
    }
}
