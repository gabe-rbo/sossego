import CardCore
import SuiteCore
@testable @_spi(Tuning) import PoquerRules

typealias State = PoquerRules.State
typealias Move = PoquerRules.Move
typealias Options = PoquerOptions

/// Lê "A♠ 10♥ K♦".
func cards(_ text: String) -> [Card] {
    let ranks: [Substring: Rank] = ["A": .ace, "J": .jack, "Q": .queen, "K": .king]
    let suits: [Character: Suit] = ["♣": .clubs, "♦": .diamonds, "♥": .hearts, "♠": .spades]
    return text.split(separator: " ").map { word in
        let rank = word.dropLast()
        return Card(ranks[rank] ?? Rank(rawValue: Int(rank)!)!, suits[word.last!]!)
    }
}

func rank(_ text: String) -> HandRank { HandRank(cards(text)) }

extension State {
    func after(_ moves: Move...) -> State? { after(moves) }
    func after(_ moves: [Move]) -> State? {
        moves.reduce(State?.some(self)) { state, move in state.flatMap { PoquerRules.applying(move, to: $0) } }
    }

    /// Uma mão com o botão no lugar 0, estas fichas, estas cartas e esta mesa.
    static func table(chips: [Int], hands: [String] = [], board: String = "", options: Options = Options()) throws -> State {
        var options = options
        options.players = chips.count
        var state = try PoquerRules.newGame(options: options, seed: 1)
        // Refaz a primeira mão a partir de uma anterior já encerrada, com o botão um lugar antes.
        (state.isOver, state.handNumber, state.people) = (true, 0, Array(chips.indices))
        for seat in chips.indices { state.players[seat].chips = chips[seat] }
        state.button = chips.count - 1
        while !(state.players[(state.button + 1) % chips.count].chips > 0) { state.button += 1 }
        state = state.after(.nextHand)!
        let wanted = hands.map(cards), top = cards(board)
        var rest = [Card].decks(1).filter { card in !top.contains(card) && !wanted.joined().contains(card) }
        for seat in chips.indices where chips[seat] > 0 {
            state.players[seat].cards = seat < wanted.count && !wanted[seat].isEmpty ? wanted[seat] : [rest.removeLast(), rest.removeLast()]
        }
        state.deck = rest + top.reversed()
        return state
    }

    /// Outra mesa que o lugar não distinguiria desta.
    func reimagined(for seat: Int, _ random: inout SeededGenerator) -> State {
        var other = self
        other.redeal(knowing: seat, random: SeededGenerator(seed: random.next()))
        return other
    }

    var isWhole: Bool {
        let all = deck + board + players.flatMap(\.cards)
        return all.count == 52 && Set(all).count == 52
    }
}

let everyVariant: [Options] = [2, 3, 6].flatMap { players in
    Options.Limit.allCases.flatMap { limit in
        [Options(players: players, limit: limit, stack: 500, growth: 4, hasAnte: true), Options(players: players, limit: limit, stack: 1000, growth: 8)]
    }
}

/// Joga ao acaso sem esvaziar as fichas logo: as apostas grandes são raras.
func someMove(_ state: State, _ random: inout SeededGenerator) -> Move {
    let moves = PoquerRules.legalMoves(in: state), raises = moves.count - (state.cost > 0 ? 2 : 1)
    if state.isOver || raises <= 0 || !random.chance(1, in: 4) { return moves[random.int(below: min(moves.count, state.cost > 0 ? 2 : 1))] }
    let first = moves.count - raises
    return moves[first + (random.chance(1, in: 6) ? raises - 1 : random.int(below: min(raises, 20)))]
}
