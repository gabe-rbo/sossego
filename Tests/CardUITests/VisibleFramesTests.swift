import CardCore
import CoreGraphics
import Testing

@testable import CardUI

@Suite struct VisibleFramesTests {
    private let size = CGSize(width: 100, height: 140)

    @Test func stackShowsOnlyTheTopCard() {
        let cards = [Card].decks(1).prefix(5).map { CardPlacement($0, at: .zero, isFaceUp: false) }
        let visible = cards.visibleFrames(size: size)
        #expect(visible.map(\.placement.card) == [cards[4].card])
        #expect(visible.first?.frame == CGRect(origin: .zero, size: size))
    }

    @Test func columnAndFanLeaveStrips() {
        let deck = [Card].decks(1)
        let column = (0..<3).map { CardPlacement(deck[$0], at: CGPoint(x: 0, y: 14 * $0)) }
        #expect(column.visibleFrames(size: size).map(\.frame.height) == [14, 14, 140])
        let fan = (0..<3).map { CardPlacement(deck[$0], at: CGPoint(x: 30 * $0, y: 0)) }
        #expect(fan.visibleFrames(size: size).map(\.frame.width) == [30, 30, 100])
    }

    @Test func aCoveredZoneLendsItsNameToTheFirstVisibleCard() {
        let deck = [Card].decks(1)
        let zones = [
            CardZone("monte", frame: CGRect(origin: .zero, size: size), label: "Monte"),
            CardZone("coluna", frame: CGRect(x: 200, y: 0, width: 100, height: 400), label: "Coluna 1"),
            CardZone("vazia", frame: CGRect(x: 400, y: 0, width: 100, height: 140), label: "Coluna 2"),
        ]
        let cards = [CardPlacement(deck[0], at: .zero), CardPlacement(deck[1], at: .zero)]
            + (2..<5).map { CardPlacement(deck[$0], at: CGPoint(x: 200, y: 20 * ($0 - 2))) }
        let names = zones.namesOfCovered(by: cards.visibleFrames(size: size).map(\.placement))
        #expect(names.covered == ["monte": deck[1], "coluna": deck[2]])
        #expect(names.byCard == [deck[1]: "Monte", deck[2]: "Coluna 1"])
    }

    @Test func separateCardsStayWhole() {
        let deck = [Card].decks(1)
        let far = [CardPlacement(deck[0], at: .zero), CardPlacement(deck[1], at: CGPoint(x: 0, y: 300))]
        #expect(far.visibleFrames(size: size).allSatisfy { $0.frame.size == size })
    }

    @Test func squeezedColumnsFitAndKeepTheOpenCardsReadable() {
        let metrics = CardMetrics(width: 76)
        #expect(metrics.steps(faceDown: 2, faceUp: 3, room: 400) == (metrics.closedStep, metrics.openStep))
        for (down, up, room) in [(6, 12, 200.0), (0, 19, 214), (5, 16, 250), (6, 1, 30)] {
            let steps = metrics.steps(faceDown: down, faceUp: up, room: room)
            #expect(CGFloat(down) * steps.closed + CGFloat(up - 1) * steps.open <= room + 0.01)
            // As fechadas cedem primeiro.
            #expect(steps.open == metrics.openStep || down == 0 || steps.closed < metrics.closedStep)
        }
    }

    @Test func onlyTheCardBelowHidesTheIndex() {
        let (a, b, c) = (Card(.ace, .clubs), Card(.two, .clubs), Card(.three, .clubs))
        let column = [CardPlacement(a, at: .zero), CardPlacement(b, at: CGPoint(x: 0, y: 11)), CardPlacement(c, at: CGPoint(x: 20, y: 11))]
        #expect(column.visibleHeight(at: 0) == 11)
        #expect(column.visibleHeight(at: 1) == nil)
        #expect(column.visibleHeight(at: 2) == nil)
        #expect([CardPlacement(a, at: .zero, isFaceUp: false), column[1]].visibleHeight(at: 0) == nil)
    }
}
