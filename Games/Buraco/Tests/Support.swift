import BuracoRules
import CardCore
import SuiteCore

typealias State = BuracoRules.State
typealias Move = BuracoRules.Move
typealias Play = BuracoRules.Play
typealias Options = BuracoOptions

/// Lê cartas como "3c 4c Kh As *" (c paus, d ouros, h copas, s espadas, * coringa). A segunda vez que uma
/// carta aparece em todo o teste precisa de um apóstrofo: "3c'".
func cards(_ text: String) -> [Card] {
    var jokers = 0
    return text.split(separator: " ").map { word in
        if word.hasPrefix("*") {
            let number = Int(word.dropFirst()) ?? { defer { jokers += 1 }; return jokers }()
            return Card.joker(number % 2, deck: number / 2)
        }
        let deck = word.hasSuffix("'") ? 1 : 0
        let body = deck == 1 ? word.dropLast() : word
        let suit: Suit = ["c": .clubs, "d": .diamonds, "h": .hearts, "s": .spades][body.last!]!
        let ranks: [Substring: Rank] = ["A": .ace, "J": .jack, "Q": .queen, "K": .king]
        let symbol = body.dropLast()
        return Card(ranks[symbol] ?? Rank(rawValue: Int(symbol)!)!, suit, deck: deck)
    }
}

func card(_ text: String) -> Card { cards(text)[0] }

func lay(_ text: String, onto: Int? = nil) -> Move { .lay([Play(cards(text), onto: onto)]) }

extension State {
    func after(_ moves: Move...) -> State? {
        moves.reduce(State?.some(self)) { state, move in state.flatMap { BuracoRules.applying(move, to: $0) } }
    }
}

/// As variantes prontas e mesas com todas as regras da casa trocadas, nos dois formatos.
let everyVariant: [Options] = {
    let house = Options(
        sets: .acesAndKings, twosCanTurnNatural: false, pileFitsMelds: false, goingOut: .clean,
        mustDiscardToGoOut: true, mortoPenalty: .never, openingMinimum: 75, jokerPoints: 50, twoPoints: 20,
        bigCanastras: false, goingOutPoints: 50)
    let bare = Options(jokerCount: 0, sets: .aces, pile: .open)
    let large = Options(
        handSize: 15, jokerCount: 2, twosFormSets: true, mortoPenalty: .always, mortoBecomesStock: false,
        openingMinimum: 120, openingAlways: true, jokerPoints: 30, acePoints: 20, dirtyPoints: 150,
        cleanPoints: 300, fullSetIsBig: true, goingOutPoints: 200)
    let small = Options(handSize: 9, jokerCount: 0, twosFormSets: true, pile: .open, twoPoints: 25)
    return Options.Table.allCases.flatMap { table in
        ([.closed, .stbl, .open, .withoutJokers, house, bare, large, small] as [Options]).map {
            var options = $0
            options.table = table
            return options
        }
    }
}()
