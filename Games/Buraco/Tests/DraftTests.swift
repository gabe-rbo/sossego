@testable import BuracoRules
import CardCore
import SuiteCore
import Testing

/// Montar a primeira baixada jogo a jogo, quando a mesa pede um mínimo.
@Suite struct DraftTests {
    /// A mão em que o jogo decidia sozinho: 75 pontos pedidos, 9 de copas em cima do lixo e três 2 na mão.
    private static let hand = "2c 10c Qc 2d 6d 8d Kd 2h 10h 8s 10s"
    private static let pile = "5c 5c' 6c 8c 9c Jc 4d 4d' 8d' 9d Ah 3h 5h Kh 9h"

    private func table(minimum: Int = 75, phase: BuracoRules.Phase = .draw, hand: String = hand, pile: String = pile) throws -> State {
        var options = Options.withoutJokers
        (options.table, options.target, options.openingMinimum) = (.pairs, .standard, minimum)
        let others = ["3c 4c 7c 3c' 4c'", "3s 4s 5s 6s", "7s 9s Js Qs"].map(cards)
        return try #require(State(options: options, hands: [cards(hand)] + others, pile: cards(pile), phase: phase, scores: [1500, 0]))
    }

    private func build(_ state: State, _ melds: String...) throws -> BuracoRules.Draft {
        let empty = try #require(BuracoRules.Draft(in: state))
        return try melds.reduce(empty) { try #require($0.adding(cards($1))) }
    }

    @Test func theMinimumCostsThreeWildsInThatHand() throws {
        let state = try table()
        // Nenhum jogo limpo usa o 9, e dois jogos não chegam a 75.
        #expect(Options.withoutJokers.points(cards("9h 10h 2c")) == 35)
        for other in ["10c 2d Qc", "8s 2d 10s", "6d 2d 8d"] {
            #expect(state.after(.takePile([Play(cards("9h 10h 2c")), Play(cards(other))])) == nil)
        }
        let moves = BuracoRules.pileMoves(in: state)
        #expect(!moves.isEmpty)
        for move in moves {
            let melds = try #require(state.after(move)).melds[0]
            #expect(melds.count == 3 && melds.allSatisfy { !$0.isClean })
        }
    }

    @Test func thePlayerChoosesEveryMeldAndEveryWild() throws {
        let state = try table()
        let first = try build(state, "10h 2h")
        #expect(first.points == 35 && first.missing == 40 && first.move == nil && !first.needsTop)
        #expect(first.melds[0].cards == cards("9h 10h 2h"))
        let second = try #require(first.adding(cards("8s 2d 10s")))
        #expect(second.missing == 5 && second.move == nil)
        let third = try #require(second.adding(cards("10c 2c Qc")))
        #expect(third.points == 105 && third.missing == 0)
        let move = try #require(third.move)
        let end = try #require(state.after(move))
        #expect(end.melds[0] == third.melds && end.pile.isEmpty)
        #expect(Set(end.hands[0]) == Set(cards("6d 8d Kd \(Self.pile)")).subtracting(cards("9h")))
    }

    @Test func nothingHappensBeforeTheConfirmation() throws {
        let state = try table()
        let draft = try build(state, "10h 2h", "8s 2d 10s")
        #expect(draft.state == state)
        // A mesa desenhada tem as mesmas cartas, cada uma uma vez.
        let shown = draft.shown
        #expect(shown.allCards.count == state.allCards.count && Set(shown.allCards) == Set(state.allCards))
        #expect(shown.hands[0] == cards("2c 10c Qc 6d 8d Kd") && shown.pile == state.pile.dropLast() && shown.melds[0] == draft.melds)
        // Cartas já usadas, de outra mão ou de dentro do lixo não entram.
        for other in ["10s 2d 8s", "2c 2d 10c", "3s 4s 5s", "4d 5c 6c", "Ah 3h 2c", "10c Qc"] {
            #expect(draft.adding(cards(other)) == nil)
        }
    }

    @Test func meldsGrowAndComeApart() throws {
        let state = try table(hand: "2c 10c Qc 2d Jh Qh Kd 2h 10h 8s 10s")
        let draft = try build(state, "10h Jh")
        #expect(draft.melds[0].isClean && draft.points == 30)
        #expect(draft.adding(cards("Qh"), to: 0)?.points == 40)
        #expect(draft.adding(cards("10c"), to: 0) == nil && draft.adding(cards("Qh"), to: 1) == nil)
        let two = try #require(draft.adding(cards("10c 2c Qc")))
        // Sem o jogo da carta de cima, ela volta para o lixo e vai com o próximo.
        let left = two.removing(0)
        #expect(left.needsTop && left.canUseTop && left.move == nil && left.shown.pile == state.pile)
        let again = try #require(left.adding(cards("10h Jh Qh")))
        #expect(!again.needsTop && again.points == 75)
        #expect(again.move == .takePile([Play(cards("9h 10h Jh Qh")), Play(cards("10c 2c Qc"))]))
        #expect(draft.removing(0).melds.isEmpty)
    }

    /// O 2 no lugar dele não suja o jogo, e as cartas do lixo servem depois de levá-lo.
    @Test func withoutTheMinimumTheOtherTwosStayClean() throws {
        let state = try table(minimum: 0)
        #expect(BuracoRules.Draft(in: state) == nil)
        let move = try #require(BuracoRules.destinations(for: cards("10h 2c"), in: state).first?.move)
        let end = try #require(state.after(move, lay("Ah 2h 3h"), lay("8c 9c 10c Jc Qc")))
        #expect(end.melds[0].map(\.isClean) == [false, true, true])
    }

    @Test func afterDrawingItIsTheSame() throws {
        let state = try table(phase: .play, hand: "9h 10h Jh Qh Kd As Ad Ac 4h 9c", pile: "Kc")
        let first = try build(state, "As Ad Ac")
        #expect(first.top == nil && !first.needsTop && first.points == 45 && first.move == nil && first.shown.pile == state.pile)
        let both = try build(state, "As Ad Ac", "9h 10h Jh Qh")
        let move = try #require(both.move)
        let end = try #require(state.after(move))
        #expect(both.points == 85 && end.melds[0] == both.melds && end.hands[0] == cards("Kd 4h 9c"))
        // Um jogo por vez: quem escolhe o que vai em cada um é o jogador.
        #expect(BuracoRules.Draft(in: state)?.adding(cards("As Ad Ac 9h 10h Jh Qh")) == nil)
    }

    @Test func onlyWhenTheTableAsksForIt() throws {
        #expect(BuracoRules.Draft(in: try table(minimum: 0, phase: .play)) == nil)
        let open = try #require(State(options: Options(pile: .open, openingMinimum: 75, openingAlways: true),
                                      hands: [cards("9h 10h Jh Kd"), cards("3d 5s")], pile: cards("4c"), phase: .draw))
        #expect(BuracoRules.Draft(in: open) == nil)
        let laid = try #require(State(options: Options(openingMinimum: 75, openingAlways: true),
                                      hands: [cards("9h 10h Jh Kd"), cards("3d 5s")], melds: [[cards("4c 5c 6c")], []]))
        #expect(BuracoRules.Draft(in: laid) == nil)
    }

    /// O aviso de que dá para levar o lixo, ou de que dá para abrir, concorda com experimentar todas as divisões da mão.
    @Test(arguments: [50, 75, 90, 100]) func openingsMissNothing(minimum: Int) throws {
        var possible = 0, missed = 0
        for seed in 0..<120 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            var options = Options.withoutJokers
            (options.openingMinimum, options.openingAlways) = (minimum, true)
            options.sets = seed % 2 == 0 ? .aces : .any
            let deck = random.shuffled(options.deck)
            let hand = Array(deck[0..<11]), top = deck[11]
            let state = try #require(State(options: options, hands: [hand, Array(deck[12..<20])], pile: [top], phase: .draw))
            let all = hand + [top]
            // A maior soma de jogos sem cartas em comum, para cada conjunto de cartas.
            var single = [Int](repeating: 0, count: 1 << all.count)
            for mask in single.indices where mask.nonzeroBitCount >= 3 {
                let group = all.indices.filter { mask >> $0 & 1 == 1 }.map { all[$0] }
                if Meld.arrange(group, options: options) != nil { single[mask] = options.points(group) }
            }
            var best = [Int](repeating: 0, count: 1 << hand.count)
            for mask in best.indices.dropFirst() {
                let low = mask & -mask
                best[mask] = best[mask ^ low]
                var part = mask
                while part > 0 {
                    if part & low != 0, single[part] > 0 { best[mask] = max(best[mask], single[part] + best[mask ^ part]) }
                    part = (part - 1) & mask
                }
            }
            let bit = 1 << hand.count
            let works = (0..<bit).contains { single[$0 | bit] > 0 && single[$0 | bit] + best[(bit - 1) ^ $0] >= minimum }
            if works { possible += 1 }
            let moves = BuracoRules.pileMoves(in: state)
            #expect(works || moves.isEmpty)
            if works, moves.isEmpty { missed += 1 }
        }
        #expect(possible > 0 && missed == 0, "escaparam \(missed) de \(possible)")
    }
}
