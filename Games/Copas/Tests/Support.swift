import CardCore
import SuiteCore
@testable @_spi(Tuning) import CopasRules

typealias State = CopasRules.State
typealias Move = CopasRules.Move
typealias Options = CopasOptions

/// Lê cartas como "3c 4c Kh As" (c paus, d ouros, h copas, s espadas).
func cards(_ text: String) -> [Card] {
    text.split(separator: " ").map { word in
        let suit: Suit = ["c": .clubs, "d": .diamonds, "h": .hearts, "s": .spades][word.last!]!
        let ranks: [Substring: Rank] = ["A": .ace, "J": .jack, "Q": .queen, "K": .king]
        let symbol = word.dropLast()
        return Card(ranks[symbol] ?? Rank(rawValue: Int(symbol)!)!, suit)
    }
}

/// Um naipe inteiro para cada lugar: quem tem espadas é o 1, copas o 2, ouros o 3 e paus o 0.
let oneSuitEach = [Suit.clubs, .spades, .hearts, .diamonds].map { suit in Rank.allCases.map { Card($0, suit) } }

func legalMoves(_ state: State, _ random: inout SeededGenerator) -> Move? {
    switch state.phase {
    case .pass: .pass(Array(random.shuffled(state.hands[CopasRules.seatToMove(in: state)!.index]).prefix(3)))
    case .play: random.element(of: CopasRules.legalCards(in: state)).map(Move.play)
    case .over: state.isMatchOver ? nil : .nextHand
    }
}

extension State {
    func after(_ moves: Move...) -> State? {
        moves.reduce(State?.some(self)) { state, move in state.flatMap { CopasRules.applying(move, to: $0) } }
    }

    /// Outra posição que o lugar da observação não distingue desta: só muda o que ele não vê.
    func disguised(for seat: Int, random: inout SeededGenerator) -> State {
        var other = self
        let table = CopasTable(CopasRules.observation(of: self, for: Seat(seat)))
        var engine = table.engine
        table.fill(&engine, remembering: false, random: &random)
        for index in 0..<4 where index != seat {
            other.hands[index] = [Card].decks().filter { engine.hands[index] & CopasEngine.bit($0) != 0 }.sortedForCopas()
            // O que os outros passaram também é segredo.
            if other.passed[index] != nil {
                other.passed[index] = phase == .pass ? Array(other.hands[index].prefix(3)) : cards("2h 3h 4h")
            }
        }
        return other
    }
}

/// Todas as combinações de regras.
let everyVariant: [Options] = [true, false].flatMap { passes in
    [true, false].flatMap { first in
        [true, false].flatMap { queen in
            [true, false].flatMap { jack in
                Options.Moon.allCases.map {
                    Options(target: .short, passes: passes, pointsOnFirstTrick: first, queenBreaksHearts: queen,
                            jackOfDiamonds: jack, moon: $0)
                }
            }
        }
    }
}
