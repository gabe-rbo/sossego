import CardCore
import SuiteCore
@testable @_spi(Tuning) import MauMauRules

typealias State = MauMauRules.State
typealias Move = MauMauRules.Move
typealias Options = MauMauOptions

/// Lê cartas como "3c 4c Kh As" (c paus, d ouros, h copas, s espadas) e "*" para um curinga. Repetida vira a do
/// segundo baralho.
func cards(_ text: String) -> [Card] {
    var used: Set<Card> = []
    return text.split(separator: " ").map { word in
        if word == "*" {
            let joker = [Card.joker(0), .joker(1), .joker(0, deck: 1), .joker(1, deck: 1)].first { !used.contains($0) }!
            used.insert(joker)
            return joker
        }
        let suit: Suit = ["c": .clubs, "d": .diamonds, "h": .hearts, "s": .spades][word.last!]!
        let ranks: [Substring: Rank] = ["A": .ace, "J": .jack, "Q": .queen, "K": .king]
        let symbol = word.dropLast()
        let rank = ranks[symbol] ?? Rank(rawValue: Int(symbol)!)!
        let card = used.contains(Card(rank, suit)) ? Card(rank, suit, deck: 1) : Card(rank, suit)
        used.insert(card)
        return card
    }
}

func card(_ text: String) -> Card { cards(text)[0] }

extension State {
    func after(_ moves: Move...) -> State? {
        moves.reduce(State?.some(self)) { state, move in state.flatMap { MauMauRules.applying(move, to: $0) } }
    }

    /// Uma posição montada: as mãos dadas, `pile` na mesa e o resto no monte, com as cartas de `next` para sair primeiro.
    /// A vez é do lugar 0.
    static func table(
        _ hands: [String], pile: String, next: String = "", options: Options = .standard, points: [Int]? = nil
    ) throws -> State {
        var options = options
        options.players = hands.count
        var state = try MauMauRules.newGame(options: options, seed: 1)
        let all = cards((hands + [pile, next]).joined(separator: " "))
        var rest = all[...]
        func take(_ text: String) -> [Card] {
            let count = text.split(separator: " ").count
            defer { rest = rest.dropFirst(count) }
            return Array(rest.prefix(count))
        }
        state.hands = hands.map(take)
        state.pile = take(pile)
        state.suit = state.top.suit!
        state.stock = options.deck.filter { !all.contains($0) } + rest.reversed()
        (state.starter, state.turn) = (0, 0)
        if let points { state.points = points }
        return state
    }
}

extension Options {
    func seated(_ players: Int, _ length: Length) -> Options {
        var result = self
        (result.players, result.length) = (players, length)
        return result
    }
}

let everyVariant: [Options] = [2, 3, 4, 6].flatMap { players in
    Options.Length.allCases.flatMap { length in
        [0, 1, 2, 3, 4].map { index in
            switch index {
            case 0: Options(players: players, length: length)
            case 1: Options(players: players, length: length, handSize: 5, draw: .untilPlayable, jokers: true,
                            stacks: false, nines: false, announces: false, endsOnSpecial: false)
            case 2: Options.standard.with(rulesOf: Options.presets.first { $0.name == "Alemão" }!.options).seated(players, length)
            // O caso mais apertado: poucas cartas sem efeito e quase nada no monte.
            case 3: Options(players: players, length: length, handSize: 9, jokers: true, endsOnSpecial: false,
                            deckKind: .short, ace: .again, eightSkips: true, jackOnJack: false)
            default: Options(players: players, length: length, handSize: 9, draw: .untilPlayable, jokers: true)
            }
        }
    }
}
