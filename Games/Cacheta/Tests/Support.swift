import CardCore
import SuiteCore
@testable @_spi(Tuning) import CachetaRules

typealias State = CachetaRules.State
typealias Move = CachetaRules.Move
typealias Options = CachetaOptions

/// Lê cartas como "3c 4c Kh As" (c paus, d ouros, h copas, s espadas). Repetida vira a do segundo baralho.
func cards(_ text: String) -> [Card] {
    var used: Set<Card> = []
    return text.split(separator: " ").map { word in
        let suit: Suit = ["c": .clubs, "d": .diamonds, "h": .hearts, "s": .spades][word.last!]!
        let ranks: [Substring: Rank] = ["A": .ace, "J": .jack, "Q": .queen, "K": .king]
        let symbol = word.dropLast()
        let rank = ranks[symbol] ?? Rank(rawValue: Int(symbol)!)!
        let card = used.contains(Card(rank, suit)) ? Card(rank, suit, deck: 1) : Card(rank, suit)
        used.insert(card)
        return card
    }
}

extension State {
    func after(_ moves: Move...) -> State? {
        moves.reduce(State?.some(self)) { state, move in state.flatMap { CachetaRules.applying(move, to: $0) } }
    }

    /// Uma posição montada: as mãos dadas, o resto no monte, com as cartas de `top` para sair primeiro.
    static func table(
        _ hands: [String], vira: String = "Ks", top: String = "", options: Options = .standard, lives: [Int]? = nil
    ) throws -> State {
        var options = options
        options.players = hands.count
        var state = try CachetaRules.newGame(options: options, seed: 1)
        let all = cards((hands + [vira, top]).joined(separator: " "))
        var rest = all[...]
        state.hands = hands.map { text in
            let count = text.split(separator: " ").count
            defer { rest = rest.dropFirst(count) }
            return Array(rest.prefix(count))
        }
        state.vira = rest.removeFirst()
        state.stock = [Card].decks(2).filter { !all.contains($0) } + rest.reversed()
        (state.starter, state.turn) = (0, 0)
        if let lives { state.lives = lives }
        return state
    }
}

let everyVariant: [Options] = [2, 3, 4].flatMap { players in
    [Options(players: players, lives: .five, wild: .none, jokers: true, repeatsSuits: true, allowsRunning: true),
     Options(players: players, lives: .five, wild: .deuces, tenCardsCostTwo: false, jokers: true, allowsRunning: true)] +
    Options.Wild.allCases.flatMap { wild in
        [true, false].map { flag in
            Options(players: players, lives: .five, wild: wild, claimsOutOfTurn: flag, tenCardsCostTwo: flag,
                    discardedWildIsPlain: flag)
        }
    }
}
