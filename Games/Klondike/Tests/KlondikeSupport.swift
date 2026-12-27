import CardCore
import KlondikeRules
import SuiteCore

typealias State = KlondikeRules.State
typealias Move = KlondikeRules.Move
typealias Pile = KlondikeRules.Pile
typealias Column = KlondikeRules.Column
typealias Options = KlondikeRules.Options

let allOptions = KlondikeRules.DrawCount.allCases.flatMap { draw in
    KlondikeRules.PassLimit.allCases.map { Options(draw: draw, passLimit: $0) }
}

func card(_ rank: Rank, _ suit: Suit) -> Card { Card(rank, suit) }

func up(_ cards: Card...) -> Column { Column(faceUp: cards) }

/// Uma posição parcial: `ranks` diz até onde vai cada fundação (paus, ouros, copas, espadas)
/// e toda carta não mencionada fica no monte, ou em `rest` se o monte for informado.
func position(
    _ options: Options = Options(), columns: [Column] = [], ranks: [Int] = [0, 0, 0, 0],
    waste: [Card] = [], passes: Int = 1
) -> State {
    let tableau = columns + Array(repeating: Column(), count: 7 - columns.count)
    let foundations = Suit.allCases.map { suit in
        Rank.allCases.prefix(ranks[suit.rawValue]).map { Card($0, suit) }
    }
    let used = Set(waste + foundations.flatMap { $0 } + tableau.flatMap { $0.faceDown + $0.faceUp })
    let stock = [Card].decks().filter { !used.contains($0) }
    return State(
        options: options, stock: stock, waste: waste, foundations: foundations, tableau: tableau,
        passesUsed: passes)!
}

func play(_ moves: [Move], on state: State) -> State? {
    moves.reduce(State?.some(state)) { current, move in current.flatMap { KlondikeRules.applying(move, to: $0) } }
}

func move(_ from: Pile, _ to: Pile, _ count: Int = 1) -> Move { .move(from: from, to: to, count: count) }

func allCards(_ state: State) -> [Card] {
    state.stock + state.waste + state.foundations.flatMap { $0 }
        + state.tableau.flatMap { $0.faceDown + $0.faceUp }
}
