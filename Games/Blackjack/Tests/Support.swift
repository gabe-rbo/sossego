import CardCore
import SuiteCore
@testable @_spi(Tuning) import BlackjackRules

typealias State = BlackjackRules.State
typealias Move = BlackjackRules.Move
typealias Options = BlackjackOptions

/// Lê valores como "A 10 K 7" e dá cartas de naipes e baralhos diferentes.
func cards(_ text: String) -> [Card] {
    var used: [Rank: Int] = [:]
    return text.split(separator: " ").map { word in
        let ranks: [Substring: Rank] = ["A": .ace, "J": .jack, "Q": .queen, "K": .king]
        let rank = ranks[word] ?? Rank(rawValue: Int(word)!)!
        defer { used[rank, default: 0] += 1 }
        let copy = used[rank, default: 0]
        return Card(rank, Suit.allCases[copy % 4], deck: copy / 4)
    }
}

func value(_ text: String) -> HandValue { HandValue(cards(text)) }

extension State {
    func after(_ moves: Move...) -> State? { after(moves) }
    func after(_ moves: [Move]) -> State? {
        moves.reduce(State?.some(self)) { state, move in state.flatMap { BlackjackRules.applying(move, to: $0) } }
    }

    /// Uma mesa em que as próximas cartas são `next`, e o lugar 0 é o primeiro. A ordem é a de sempre: uma carta para cada
    /// lugar, uma para a banca, e outra vez.
    static func table(_ next: String, options: Options = Options(players: 1), chips: [Int]? = nil) throws -> State {
        var state = try BlackjackRules.newGame(options: options, seed: 1)
        let top = cards(next)
        state.shoe = [Card].decks(options.decks).filter { !top.contains($0) } + top.reversed()
        (state.first, state.turn) = (0, 0)
        for (seat, chips) in (chips ?? []).enumerated() { state.players[seat].chips = chips }
        return state
    }

    /// Outra mesa que ninguém distinguiria desta.
    func reimagined(_ random: inout SeededGenerator) -> State {
        var other = self
        other.deal(hidden: Set(shoe + (isHoleHidden ? [dealer[1]] : [])), random: SeededGenerator(seed: random.next()))
        return other
    }
}

let everyVariant: [Options] = [1, 2, 5].flatMap { players in
    [true, false].flatMap { flag in
        Options.Doubling.allCases.map { doubling in
            Options(players: players, rounds: 10, decks: flag ? 2 : 8, payout: flag ? .threeToTwo : .sixToFive, hitsSoft17: flag,
                    doubling: doubling, doublesAfterSplit: flag, maxHands: flag ? 4 : 2, surrenders: flag, insures: flag || doubling == .any,
                    holeCard: flag != (doubling == .tenOrEleven))
        }
    }
}
