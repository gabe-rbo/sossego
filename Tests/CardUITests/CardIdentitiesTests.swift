import CardCore
import CoreGraphics
import Testing
@testable import CardUI

@Suite struct CardIdentitiesTests {
    private let deck = [Card].decks(1)
    private func back(_ card: Int, _ x: CGFloat, _ y: CGFloat = 0) -> CardPlacement {
        CardPlacement(deck[card], at: CGPoint(x: x, y: y), isFaceUp: false)
    }
    private func face(_ card: Int, _ x: CGFloat, _ y: CGFloat = 0) -> CardPlacement {
        CardPlacement(deck[card], at: CGPoint(x: x, y: y))
    }

    @Test func backsStayWhereTheyAre() {
        var table = CardIdentities()
        let ids = table.ids(for: [back(0, 0), back(1, 10), back(2, 20), face(3, 50)])
        #expect(Set(ids).count == 4)
        // As cartas fechadas foram sorteadas de novo.
        #expect(table.ids(for: [back(2, 0), back(0, 10), back(1, 20), face(3, 60)]) == ids)
        #expect(table.ids(for: [back(2, 0), back(0, 10), back(1, 20), face(3, 60)]) == ids)
    }

    @Test func thePlayedCardComesFromItsHand() {
        var table = CardIdentities()
        // Dois adversários com duas cartas cada um, longe um do outro.
        let ids = table.ids(for: [back(0, 0), back(1, 10), back(2, 500), back(3, 510)])
        // O da direita joga uma carta que estava, por acaso, na mão falsa do outro.
        let after = table.ids(for: [back(4, 0), back(5, 10), back(6, 500), face(0, 400)])
        #expect(after == [ids[0], ids[1], ids[2], ids[3]])
    }

    @Test func aDrawnCardLeavesTheTopOfThePile() {
        var table = CardIdentities()
        let ids = table.ids(for: [back(0, 0), back(1, 0), back(2, 0), face(9, 100)])
        #expect(table.ids(for: [back(5, 0), back(6, 0), face(9, 100), face(7, 120)]) == [ids[0], ids[1], ids[3], ids[2]])
    }

    @Test func newCardsGetNewNumbers() {
        var table = CardIdentities()
        let ids = table.ids(for: [face(0, 0)])
        let after = table.ids(for: [face(0, 5), face(1, 10)])
        #expect(after[0] == ids[0] && after[1] != ids[0])
        #expect(table.ids(for: []) == [])
    }
}
