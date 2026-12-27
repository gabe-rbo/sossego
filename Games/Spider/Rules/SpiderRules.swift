import CardCore
import SuiteCore

/// Paciência Spider: 104 cartas em dez colunas. Uma sequência do rei ao ás do mesmo naipe sai da mesa, e o
/// jogo termina quando as oito saíram.
///
/// Em todas as pilhas, o topo é o **último** elemento do vetor.
public enum SpiderRules: GameRules {
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static let columnCount = 10
    public static let runCount = 8

    /// Quantos naipes há nas 104 cartas. Quanto mais, mais difícil.
    public enum SuitCount: Int, CaseIterable, Codable, Sendable {
        case one = 1, two = 2, four = 4

        public var suits: [Suit] {
            switch self {
            case .one: [.spades]
            case .two: [.hearts, .spades]
            case .four: Suit.allCases
            }
        }

        /// As 104 cartas, todas distintas: cada cópia de um naipe vem de um baralho.
        public var deck: [Card] {
            (0..<(SpiderRules.runCount / rawValue)).flatMap { deck in
                suits.flatMap { suit in Rank.allCases.map { Card($0, suit, deck: deck) } }
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var suits: SuitCount
        /// A regra comum não deixa distribuir enquanto houver coluna vazia.
        public var dealOntoEmpty: Bool

        public init(suits: SuitCount = .one, dealOntoEmpty: Bool = false) {
            self.suits = suits
            self.dealOntoEmpty = dealOntoEmpty
        }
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

    public enum Move: Codable, Hashable, Sendable {
        /// Uma carta aberta do monte em cada coluna.
        case deal
        /// Leva as `count` cartas do topo da coluna `from` para a coluna `to`.
        case move(from: Int, to: Int, count: Int)
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: Options
        public internal(set) var columns: [Column]
        public internal(set) var stock: [Card]
        /// As sequências retiradas, cada uma do rei ao ás, na ordem em que saíram.
        public internal(set) var completed: [[Card]]

        /// Monta uma posição qualquer, ou devolve `nil` se ela for impossível.
        public init?(options: Options = Options(), columns: [Column], stock: [Card] = [], completed: [[Card]] = []) {
            self.options = options
            self.columns = columns
            self.stock = stock
            self.completed = completed
            guard isValid else { return nil }
        }

        init(dealing options: Options, columns: [Column], stock: [Card]) {
            self.options = options
            self.columns = columns
            self.stock = stock
            completed = []
        }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            options = try values.decode(Options.self, forKey: .options)
            columns = try values.decode([Column].self, forKey: .columns)
            stock = try values.decode([Card].self, forKey: .stock)
            completed = try values.decode([[Card]].self, forKey: .completed)
            guard isValid else {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: decoder.codingPath, debugDescription: "Posição de paciência impossível"))
            }
        }

        public var cardsInColumns: Int { columns.reduce(0) { $0 + $1.faceDown.count + $1.faceUp.count } }

        private var isValid: Bool {
            guard columns.count == SpiderRules.columnCount else { return false }
            let all = stock + completed.flatMap { $0 } + columns.flatMap { $0.faceDown + $0.faceUp }
            guard all.count == 104, Set(all) == Set(options.suits.deck) else { return false }
            return columns.allSatisfy { $0.faceDown.isEmpty || !$0.faceUp.isEmpty }
                && completed.allSatisfy { SpiderRules.isFullRun($0) }
        }
    }

    // MARK: Partida

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var random = SeededGenerator(seed: seed)
        var deck = random.shuffled(options.suits.deck)
        let columns = (0..<columnCount).map { index in
            var cards = Array(deck.suffix(index < 4 ? 6 : 5))
            deck.removeLast(cards.count)
            let top = cards.removeLast()
            return Column(faceDown: cards, faceUp: [top])
        }
        return State(dealing: options, columns: columns, stock: deck)
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        guard isLegal(move, in: state) else { return nil }
        var next = state
        switch move {
        case .deal:
            for index in 0..<min(columnCount, next.stock.count) {
                next.columns[index].faceUp.append(next.stock.removeLast())
            }
            // Uma carta distribuída também pode completar uma sequência.
            for index in 0..<columnCount { removeFullRun(at: index, in: &next) }
        case let .move(from, to, count):
            next.columns[to].faceUp += next.columns[from].faceUp.suffix(count)
            next.columns[from].faceUp.removeLast(count)
            flip(at: from, in: &next)
            removeFullRun(at: to, in: &next)
        }
        return next
    }

    /// Só existe `.solved`: a derrota nunca é declarada, porque não é demonstrada.
    public static func status(of state: State) -> GameStatus {
        state.completed.count == runCount ? .finished(.solved) : .playing
    }

    // MARK: Legalidade

    static func isLegal(_ move: Move, in state: State) -> Bool {
        switch move {
        case .deal:
            guard !state.stock.isEmpty else { return false }
            // Com menos de dez cartas na mesa não há como encher as colunas; travar aí não teria saída.
            return state.options.dealOntoEmpty || state.cardsInColumns < columnCount
                || !state.columns.contains(where: \.isEmpty)
        case let .move(from, to, count):
            guard from != to, state.columns.indices.contains(from), state.columns.indices.contains(to),
                  count >= 1, count <= runLength(inColumn: from, of: state)
            else { return false }
            let cards = state.columns[from].faceUp
            // Em cima de qualquer carta um valor acima, de qualquer naipe; coluna vazia recebe qualquer coisa.
            guard let top = state.columns[to].faceUp.last else { return true }
            return top.rank!.rawValue == cards[cards.count - count].rank!.rawValue + 1
        }
    }

    /// Quantas cartas do topo formam uma sequência do mesmo naipe, que anda junta.
    public static func runLength(inColumn index: Int, of state: State) -> Int {
        let cards = state.columns[index].faceUp
        guard !cards.isEmpty else { return 0 }
        var length = 1
        while length < cards.count, follows(cards[cards.count - length], cards[cards.count - length - 1]) {
            length += 1
        }
        return length
    }

    /// Mesmo naipe e um valor abaixo.
    static func follows(_ card: Card, _ previous: Card) -> Bool {
        card.suit == previous.suit && card.rank!.rawValue + 1 == previous.rank!.rawValue
    }

    static func isFullRun(_ cards: [Card]) -> Bool {
        cards.count == 13 && cards.first?.rank == .king && zip(cards.dropFirst(), cards).allSatisfy(follows)
    }

    private static func removeFullRun(at index: Int, in state: inout State) {
        let run = Array(state.columns[index].faceUp.suffix(13))
        guard isFullRun(run) else { return }
        state.columns[index].faceUp.removeLast(13)
        state.completed.append(run)
        flip(at: index, in: &state)
    }

    /// Virar a carta que ficou exposta faz parte da própria jogada.
    private static func flip(at index: Int, in state: inout State) {
        if state.columns[index].faceUp.isEmpty, let card = state.columns[index].faceDown.popLast() {
            state.columns[index].faceUp = [card]
        }
    }
}
