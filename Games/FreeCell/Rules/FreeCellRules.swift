import CardCore
import SuiteCore

/// Paciência FreeCell: 52 cartas abertas em oito colunas, com células livres para guardar uma carta cada.
///
/// Em todas as pilhas, o topo é o **último** elemento do vetor.
public enum FreeCellRules: GameRules {
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static let columnCount = 8
    public static let cellRange = 1...4
    /// Quantas posições o solucionador guarda antes de desistir de uma distribuição. Mudar este número, ou a
    /// ordem das buscas, muda qual distribuição cada semente produz.
    static let dealBudget = 40_000
    static let dealAttempts = 2_000

    public struct Options: Codable, Hashable, Sendable {
        /// De 1 a 4. Quanto menos células, mais difícil.
        public var freeCells: Int

        public init(freeCells: Int = 4) { self.freeCells = freeCells }
    }

    /// Um lugar da mesa.
    public enum Pile: Hashable, Codable, Sendable {
        case cell(Int)
        case foundation(Suit)
        /// Coluna de 0 a 7.
        case column(Int)
    }

    /// Leva as `count` cartas do topo de `from` para `to`, como um gesto só.
    public struct Move: Codable, Hashable, Sendable {
        public var from: Pile
        public var to: Pile
        public var count: Int

        public init(from: Pile, to: Pile, count: Int = 1) {
            self.from = from
            self.to = to
            self.count = count
        }
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: Options
        /// Uma posição por célula livre.
        public internal(set) var cells: [Card?]
        /// Indexadas por `Suit.rawValue`, do ás para cima.
        public internal(set) var foundations: [[Card]]
        /// Cada coluna de baixo para cima.
        public internal(set) var columns: [[Card]]

        /// Monta uma posição qualquer, ou devolve `nil` se ela for impossível.
        public init?(
            options: Options = Options(), cells: [Card?]? = nil, foundations: [[Card]] = [[], [], [], []],
            columns: [[Card]]
        ) {
            self.options = options
            self.cells = cells ?? Array(repeating: nil, count: max(0, options.freeCells))
            self.foundations = foundations
            self.columns = columns
            guard isValid else { return nil }
        }

        init(dealing options: Options, columns: [[Card]]) {
            self.options = options
            self.columns = columns
            cells = Array(repeating: nil, count: options.freeCells)
            foundations = [[], [], [], []]
        }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            options = try values.decode(Options.self, forKey: .options)
            cells = try values.decode([Card?].self, forKey: .cells)
            foundations = try values.decode([[Card]].self, forKey: .foundations)
            columns = try values.decode([[Card]].self, forKey: .columns)
            guard isValid else {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: decoder.codingPath, debugDescription: "Posição de paciência impossível"))
            }
        }

        public func foundation(_ suit: Suit) -> [Card] { foundations[suit.rawValue] }

        /// As cartas de uma pilha, com o topo no fim.
        public func cards(in pile: Pile) -> [Card] {
            switch pile {
            case let .cell(index): cells.indices.contains(index) ? cells[index].map { [$0] } ?? [] : []
            case let .foundation(suit): foundation(suit)
            case let .column(index): columns.indices.contains(index) ? columns[index] : []
            }
        }

        private var isValid: Bool {
            guard FreeCellRules.cellRange.contains(options.freeCells), cells.count == options.freeCells,
                  foundations.count == Suit.allCases.count, columns.count == FreeCellRules.columnCount
            else { return false }
            let all = cells.compactMap { $0 } + foundations.flatMap { $0 } + columns.flatMap { $0 }
            guard all.count == 52, Set(all) == Set([Card].decks()) else { return false }
            return Suit.allCases.allSatisfy { suit in
                foundation(suit) == Rank.allCases.prefix(foundation(suit).count).map { Card($0, suit) }
            }
        }
    }

    // MARK: Distribuição

    /// Sorteia distribuições até o solucionador provar que uma tem solução.
    public static func newGame(options: Options, seed: UInt64) throws -> State {
        guard cellRange.contains(options.freeCells) else { throw DealFailure() }
        var random = SeededGenerator(seed: seed)
        for _ in 0..<dealAttempts {
            try Task.checkCancellation()
            let state = shuffledDeal(options: options, random: &random)
            if let solution = solution(of: state, maxStates: dealBudget), proves(solution, solves: state) {
                return state
            }
        }
        try Task.checkCancellation()
        throw DealFailure()
    }

    struct DealFailure: Error {}

    static func shuffledDeal(options: Options, random: inout SeededGenerator) -> State {
        let deck = random.shuffled([Card].decks())
        var columns = [[Card]](repeating: [], count: columnCount)
        for (index, card) in deck.enumerated() { columns[index % columnCount].append(card) }
        return State(dealing: options, columns: columns)
    }

    /// A prova: refeita pelas regras, a solução chega ao fim.
    static func proves(_ solution: [Move], solves state: State) -> Bool {
        var current = state
        for move in solution {
            guard let next = applying(move, to: current) else { return false }
            current = next
        }
        return status(of: current) == .finished(.solved)
    }

    // MARK: Jogadas

    public static func applying(_ move: Move, to state: State) -> State? {
        guard isLegal(move, in: state) else { return nil }
        var next = state
        let run = Array(state.cards(in: move.from).suffix(move.count))
        switch move.from {
        case let .cell(index): next.cells[index] = nil
        case let .foundation(suit): next.foundations[suit.rawValue].removeLast(move.count)
        case let .column(index): next.columns[index].removeLast(move.count)
        }
        switch move.to {
        case let .cell(index): next.cells[index] = run[0]
        case let .foundation(suit): next.foundations[suit.rawValue] += run
        case let .column(index): next.columns[index] += run
        }
        return next
    }

    /// Só existe `.solved`: a derrota nunca é declarada, porque não é demonstrada.
    public static func status(of state: State) -> GameStatus {
        state.foundations.allSatisfy { $0.count == Rank.allCases.count } ? .finished(.solved) : .playing
    }

    // MARK: Legalidade

    /// Quantas cartas dá para levar de uma vez até `destination`, usando as células e as colunas vazias como
    /// apoio. A coluna de destino, se estiver vazia, não serve de apoio.
    public static func capacity(to destination: Pile, in state: State) -> Int {
        let free = state.cells.count { $0 == nil }
        var empty = state.columns.count(where: \.isEmpty)
        if case let .column(index) = destination, state.columns.indices.contains(index), state.columns[index].isEmpty {
            empty -= 1
        }
        return (free + 1) << empty
    }

    static func isLegal(_ move: Move, in state: State) -> Bool {
        guard move.from != move.to else { return false }
        // O que foi para a fundação não volta.
        if case .foundation = move.from { return false }
        let available = state.cards(in: move.from)
        guard move.count >= 1, move.count <= available.count else { return false }
        let run = available.suffix(move.count)
        let first = run[run.startIndex]
        switch move.to {
        case let .cell(index):
            // Trocar de célula não muda nada.
            if case .cell = move.from { return false }
            return move.count == 1 && state.cells.indices.contains(index) && state.cells[index] == nil
        case let .foundation(suit):
            return move.count == 1 && first.suit == suit
                && first.rank?.rawValue == state.foundation(suit).count + 1
        case let .column(index):
            guard state.columns.indices.contains(index), move.count <= capacity(to: move.to, in: state),
                  zip(run.dropFirst(), run).allSatisfy({ canStack($0, on: $1) })
            else { return false }
            guard let top = state.columns[index].last else { return true }
            return canStack(first, on: top)
        }
    }

    /// Nas colunas: um valor abaixo e de cor diferente.
    static func canStack(_ card: Card, on top: Card) -> Bool {
        guard let rank = card.rank, let suit = card.suit, let topRank = top.rank, let topSuit = top.suit
        else { return false }
        return rank.rawValue + 1 == topRank.rawValue && suit.isRed != topSuit.isRed
    }
}
