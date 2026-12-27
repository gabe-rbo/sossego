import CardCore
import SuiteCore
import Testing
@testable import PoquerRules

@Suite struct HandRankTests {
    /// Todas as mãos de cinco cartas, contadas por combinação. Os números são os conhecidos.
    @Test func everyFiveCardHand() {
        let bits = [Card].decks(1).map(\.bit)
        var counts = [Int](repeating: 0, count: 9)
        for a in 0..<52 {
            for b in 0..<a {
                for c in 0..<b {
                    let three = bits[a] | bits[b] | bits[c]
                    for d in 0..<c {
                        for e in 0..<d { counts[HandRank(mask: three | bits[d] | bits[e]).category.rawValue] += 1 }
                    }
                }
            }
        }
        #expect(counts == [1_302_540, 1_098_240, 123_552, 54_912, 10_200, 5_108, 3_744, 624, 40])
    }

    /// Com sete cartas, o valor é o da melhor das 21 escolhas de cinco.
    @Test func sevenCardsAreTheBestFive() {
        var random = SeededGenerator(seed: 5)
        for _ in 0..<60_000 {
            let cards = Array(random.shuffled([Card].decks(1)).prefix(7))
            var best: HandRank?
            for a in 0..<7 {
                for b in 0..<a {
                    let rank = HandRank(cards.indices.filter { $0 != a && $0 != b }.map { cards[$0] })
                    best = best.map { max($0, rank) } ?? rank
                }
            }
            #expect(HandRank(cards) == best)
        }
    }

    @Test func order() {
        let ascending = [
            "A♠ K♥ 9♦ 5♣ 3♠", "2♠ 2♥ 5♦ 4♣ 3♠", "A♠ A♥ 9♦ 5♣ 3♠", "A♠ A♥ 9♦ 5♣ 4♠", "3♠ 3♥ 2♦ 2♣ A♠", "K♠ K♥ 2♦ 2♣ A♠", "K♠ K♥ 3♦ 3♣ 4♠",
            "2♠ 2♥ 2♦ 5♣ 4♠", "A♠ 2♥ 3♦ 4♣ 5♠", "2♠ 3♥ 4♦ 5♣ 6♠", "10♠ J♥ Q♦ K♣ A♠", "2♠ 4♠ 6♠ 8♠ 9♠", "2♠ 2♥ 2♦ A♣ A♠", "3♠ 3♥ 3♦ 2♣ 2♠",
            "2♠ 2♥ 2♦ 2♣ 3♠", "2♠ 2♥ 2♦ 2♣ 4♠", "A♠ 2♠ 3♠ 4♠ 5♠", "9♠ 10♠ J♠ Q♠ K♠", "10♠ J♠ Q♠ K♠ A♠",
        ].map(rank)
        for (low, high) in zip(ascending, ascending.dropFirst()) { #expect(low < high) }
        #expect(rank("A♠ K♥ 9♦ 5♣ 3♠") == rank("A♦ K♣ 9♥ 5♠ 3♥"))
        // Na volta do ás ao 2 não há sequência.
        #expect(rank("Q♠ K♥ A♦ 2♣ 3♠").category == .highCard)
        // A sexta e a sétima carta não desempatam.
        #expect(rank("A♠ A♥ K♦ K♣ Q♠ 5♥ 2♦") == rank("A♠ A♥ K♦ K♣ Q♠ 7♥ 3♦"))
        #expect(rank("A♠ A♥ K♦ K♣ Q♠ Q♥ 2♦") == rank("A♠ A♥ K♦ K♣ Q♠ 7♥ 3♦"))
    }

    @Test func describesItself() {
        #expect(rank("K♠ K♥ 3♦ 3♣ 4♠").ranks == [.king, .three] && rank("K♠ K♥ 3♦ 3♣ 4♠").kickers == [.four])
        #expect(rank("3♠ 3♥ 3♦ A♣ A♠").ranks == [.three, .ace] && rank("A♠ 2♥ 3♦ 4♣ 5♠").ranks == [.five])
        #expect(rank("10♠ J♠ Q♠ K♠ A♠").isRoyal && !rank("9♠ 10♠ J♠ Q♠ K♠").isRoyal)
    }
}
