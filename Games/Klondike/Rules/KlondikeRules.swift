import CardCore
import SuiteCore

/// Paciência Klondike.
///
/// Em todas as pilhas, o topo é o **último** elemento do vetor.
public enum KlondikeRules: GameRules {
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var random = SeededGenerator(seed: seed)
        var deck = random.shuffled([Card].decks())
        let tableau = (0..<columnCount).map { index in
            var cards = Array(deck.suffix(index + 1))
            deck.removeLast(index + 1)
            let top = cards.removeLast()
            return Column(faceDown: cards, faceUp: [top])
        }
        return State(dealing: options, stock: deck, tableau: tableau)
    }

    /// Virar a carta que ficou exposta faz parte da própria jogada.
    public static func applying(_ move: Move, to state: State) -> State? {
        guard isLegal(move, in: state) else { return nil }
        var next = state
        switch move {
        case .draw:
            for _ in 0..<min(state.options.draw.rawValue, next.stock.count) {
                next.waste.append(next.stock.removeLast())
            }
        case .recycle:
            // Invertido, o descarte volta a sair na mesma ordem.
            next.stock = next.waste.reversed()
            next.waste = []
            next.passesUsed += 1
        case let .move(source, destination, count):
            let run = Array(state.cards(in: source).suffix(count))
            switch source {
            case .stock: return nil
            case .waste: next.waste.removeLast()
            case let .foundation(suit): next.foundations[suit.rawValue].removeLast()
            case let .tableau(index):
                next.tableau[index].faceUp.removeLast(count)
                if next.tableau[index].faceUp.isEmpty, let card = next.tableau[index].faceDown.popLast() {
                    next.tableau[index].faceUp = [card]
                }
            }
            switch destination {
            case .stock, .waste: return nil
            case let .foundation(suit): next.foundations[suit.rawValue] += run
            case let .tableau(index): next.tableau[index].faceUp += run
            }
        }
        return next
    }

    /// Só existe `.solved`: a derrota nunca é declarada, porque não é demonstrada.
    public static func status(of state: State) -> GameStatus {
        state.foundations.allSatisfy { $0.count == Rank.allCases.count } ? .finished(.solved) : .playing
    }

    // MARK: Legalidade

    static func isLegal(_ move: Move, in state: State) -> Bool {
        switch move {
        case .draw:
            return !state.stock.isEmpty
        case .recycle:
            guard state.stock.isEmpty, !state.waste.isEmpty else { return false }
            return state.options.passLimit.maximum.map { state.passesUsed < $0 } ?? true
        case let .move(source, destination, count):
            guard source != destination, source.isValid, destination.isValid, source != .stock else { return false }
            let available = state.cards(in: source)
            guard count >= 1, count <= available.count else { return false }
            if case .tableau = source {} else if count != 1 { return false }
            let first = available[available.count - count]
            switch destination {
            case .stock, .waste:
                return false
            case let .foundation(suit):
                if case .foundation = source { return false }
                return count == 1 && first.suit == suit
                    && first.rank?.rawValue == state.foundations[suit.rawValue].count + 1
            case let .tableau(index):
                guard let top = state.tableau[index].faceUp.last else { return first.rank == .king }
                return canStack(first, on: top)
            }
        }
    }

    /// Na mesa: um valor abaixo e de cor diferente.
    static func canStack(_ card: Card, on top: Card) -> Bool {
        guard let rank = card.rank, let suit = card.suit, let topRank = top.rank, let topSuit = top.suit
        else { return false }
        return rank.rawValue + 1 == topRank.rawValue && suit.isRed != topSuit.isRed
    }
}
