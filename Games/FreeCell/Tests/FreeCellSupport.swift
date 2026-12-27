import CardCore
import FreeCellRules
import SuiteCore

typealias State = FreeCellRules.State
typealias Move = FreeCellRules.Move
typealias Pile = FreeCellRules.Pile
typealias Options = FreeCellRules.Options

func card(_ rank: Rank, _ suit: Suit) -> Card { Card(rank, suit) }

/// Uma posição de meio de jogo: tudo o que não for citado está nas fundações, que vão até onde a primeira
/// carta citada de cada naipe deixar.
func position(_ options: Options = Options(), cells: [Card] = [], columns: [[Card]]) -> State {
    let used = cells + columns.flatMap { $0 }
    let foundations = Suit.allCases.map { suit in
        let lowest = used.filter { $0.suit == suit }.map { $0.rank!.rawValue }.min() ?? 14
        return Rank.allCases.prefix(lowest - 1).map { Card($0, suit) }
    }
    let held: [Card?] = (0..<options.freeCells).map { $0 < cells.count ? cells[$0] : nil }
    let tableau = columns + Array(repeating: [], count: FreeCellRules.columnCount - columns.count)
    return State(options: options, cells: held, foundations: foundations, columns: tableau)!
}

/// De um naipe, as cartas de `high` até `low`, de cima para baixo na fundação que falta.
func from(_ low: Rank, _ suit: Suit) -> [Card] {
    Rank.allCases.filter { $0 >= low }.reversed().map { Card($0, suit) }
}

func allCards(_ state: State) -> [Card] {
    state.cells.compactMap { $0 } + state.foundations.flatMap { $0 } + state.columns.flatMap { $0 }
}

struct Broken: Error { let text: String }

/// Conferência independente da validação interna das regras.
func checkPosition(_ state: State) throws {
    let cards = allCards(state)
    guard cards.count == 52, Set(cards) == Set([Card].decks()) else { throw Broken(text: "cartas") }
    guard state.cells.count == state.options.freeCells else { throw Broken(text: "células") }
    for suit in Suit.allCases {
        for (index, card) in state.foundation(suit).enumerated() {
            guard card.suit == suit, card.rank?.rawValue == index + 1 else { throw Broken(text: "fundação") }
        }
    }
}

/// Todo o espaço de jogadas, incluindo as absurdas.
let moveSpace: [Move] = {
    let piles: [Pile] = (-1...4).map(Pile.cell) + Suit.allCases.map(Pile.foundation) + (-1...8).map(Pile.column)
    return piles.flatMap { from in piles.flatMap { to in (-1...14).map { Move(from: from, to: to, count: $0) } } }
}()

func replay(_ moves: [Move], on state: State) -> State? {
    moves.reduce(State?.some(state)) { current, move in current.flatMap { FreeCellRules.applying(move, to: $0) } }
}
