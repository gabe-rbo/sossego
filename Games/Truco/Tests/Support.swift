import CardCore
import SuiteCore
@testable @_spi(Tuning) import TrucoRules

typealias State = TrucoRules.State
typealias Move = TrucoRules.Move
typealias Options = TrucoOptions

/// Lê cartas como "3c 4c Kh As" (c paus, d ouros, h copas, s espadas).
func cards(_ text: String) -> [Card] {
    text.split(separator: " ").map { word in
        let suit: Suit = ["c": .clubs, "d": .diamonds, "h": .hearts, "s": .spades][word.last!]!
        let ranks: [Substring: Rank] = ["A": .ace, "J": .jack, "Q": .queen, "K": .king]
        let symbol = word.dropLast()
        return Card(ranks[symbol] ?? Rank(rawValue: Int(symbol)!)!, suit)
    }
}

func hands(_ texts: String...) -> [[Card]] { texts.map(cards) }

extension State {
    func after(_ moves: Move...) -> State? {
        moves.reduce(State?.some(self)) { state, move in state.flatMap { TrucoRules.applying(move, to: $0) } }
    }
}

/// As variantes prontas e uma mesa com todas as regras da casa trocadas, nos dois formatos.
let everyVariant: [Options] = {
    let house = Options(
        deck: .clean, ladder: .mineiraOito, tieLead: .tier, allTied: .first, allowsCovered: false,
        showsPartner: false, isIronBlind: false,
        length: .bestOfThree, threeAndHalf: true, hasSpecialHand: false)
    let joker = Options(ladder: .mineiraNoveOito, tieLead: .firstTier, length: .bestOfThree, threeAndHalf: true)
    let bare = Options(manilhas: .vira, deck: .clean, ladder: .tentos, tieLead: .tier, isIronBlind: false)
    return Options.Table.allCases.flatMap { table in
        ([.mineiro, .paulista, house, bare, joker] as [Options]).map {
            var options = $0
            options.table = table
            return options
        }
    }
}()

/// Fixado para sempre: a semente 2026 precisa dar sempre as mesmas cartas.
let stableHands = ["4♠ 2♠ 2♦", "K♥ Q♥ A♠", "J♣ J♠ 6♠", "6♥ K♣ 5♠"]
let stableStarter = 2
