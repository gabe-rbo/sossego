import CardCore
import Foundation
import SuiteCore
import Testing

@Suite struct CardTests {
    @Test func buracoShoeHas108DistinctCards() {
        let cards: [Card] = .decks(2, jokersPerDeck: 2)
        #expect(cards.count == 108)
        #expect(Set(cards).count == 108)
        #expect(cards.filter(\.isJoker).count == 4)
        for suit in Suit.allCases {
            for rank in Rank.allCases {
                #expect(cards.filter { $0.suit == suit && $0.rank == rank }.map(\.deck) == [0, 1])
            }
        }
    }

    @Test func cardsSurviveCoding() throws {
        let cards: [Card] = .decks(3, jokersPerDeck: 2)
        #expect(try JSONDecoder().decode([Card].self, from: JSONEncoder().encode(cards)) == cards)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Card.self, from: Data("-1".utf8)) }
    }

    @Test func handOrderIsTotalAndKeepsEveryCard() {
        var random = SeededGenerator(seed: 7)
        let shoe: [Card] = .decks(2, jokersPerDeck: 2)
        let reference = shoe.sortedForHand()
        #expect(random.shuffled(shoe).sortedForHand() == reference)
        #expect(Set(reference) == Set(shoe))
        #expect(reference.suffix(4).filter(\.isJoker).count == 4)
    }
}
