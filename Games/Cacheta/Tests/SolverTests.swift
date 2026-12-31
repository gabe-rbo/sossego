import CardCore
import SuiteCore
import Testing
@testable @_spi(Tuning) import CachetaRules

/// Um juiz lento e independente: testa todo subconjunto por força bruta, com jogos de qualquer tamanho.
enum Judge {
    typealias Slot = CachetaSolver.Slot

    static func isMeld(_ cards: [Slot], repeats: Bool = false) -> Bool {
        guard cards.count >= 3 else { return false }
        if isNatural(cards, repeats) { return true }
        // Troca um curinga por cada uma das 52 cartas.
        for index in cards.indices where cards[index].isWild {
            for type in 0..<52 {
                var copy = cards
                copy[index] = Slot(suit: type / 13, rank: type % 13 + 1, isWild: false)
                if isNatural(copy, repeats) { return true }
            }
        }
        return false
    }

    private static func isNatural(_ cards: [Slot], _ repeats: Bool) -> Bool {
        guard !cards.contains(where: \.isJoker) else { return false }
        if Set(cards.map(\.rank)).count == 1 { return repeats || Set(cards.map(\.suit)).count == cards.count }
        guard Set(cards.map(\.suit)).count == 1 else { return false }
        return [1, 14].contains { ace in
            let ranks = cards.map { $0.rank == 1 ? ace : $0.rank }.sorted()
            return zip(ranks, ranks.dropFirst()).allSatisfy { $1 == $0 + 1 }
        }
    }

    static func melds(_ cards: [Slot], repeats: Bool = false) -> Bool {
        guard let first = cards.first else { return true }
        let rest = Array(cards.dropFirst())
        for mask in 0..<(1 << rest.count) where mask.nonzeroBitCount >= 2 {
            let chosen = rest.indices.filter { mask >> $0 & 1 == 1 }
            if isMeld([first] + chosen.map { rest[$0] }, repeats: repeats),
               melds(rest.indices.filter { mask >> $0 & 1 == 0 }.map { rest[$0] }, repeats: repeats) {
                return true
            }
        }
        return false
    }
}

@Suite struct SolverTests {
    /// Uma mão sorteada perto da batida: três jogos montados e algumas trocas.
    static func hand(_ random: inout SeededGenerator, swaps: Int, count: Int) -> [Card] {
        let deck = [Card].decks(2)
        while true {
            var hand: [Card] = []
            for size in count == 9 ? [3, 3, 3] : [3, 3, 4] {
                let (suit, rank) = (random.int(below: 4), random.int(below: 14 - size + 1))
                for step in 0..<size {
                    let isSet = suit % 2 == 0
                    hand.append(Card(
                        Rank(rawValue: isSet ? rank % 13 + 1 : (rank + step) % 13 + 1)!,
                        Suit(rawValue: isSet ? step : suit)!, deck: random.int(below: 2)))
                }
            }
            for _ in 0..<swaps { hand[random.int(below: hand.count)] = random.element(of: deck)! }
            if Set(hand).count == count { return hand }
        }
    }

    @Test(arguments: 0..<4) func agreesWithBruteForce(lane: UInt64) {
        var random = SeededGenerator(seed: lane)
        var wins = 0, tens = 0
        for round in 0..<400 {
            var hand = Self.hand(&random, swaps: round % 4, count: 10)
            let repeats = round % 5 == 1
            if repeats, let twin = hand.firstIndex(where: { !hand.contains(Card($0.rank!, $0.suit!, deck: 1 - $0.deck)) }) {
                hand[(twin + 1) % 10] = Card(hand[twin].rank!, hand[twin].suit!, deck: 1 - hand[twin].deck)
            }
            // Às vezes entra um coringa impresso.
            if round % 7 == 2 { hand[random.int(below: 10)] = .joker(0) }
            let vira = random.element(of: [Card].decks())!
            let options = Options(wild: Options.Wild.allCases[round % 4])
            let slots = hand.map { CachetaSolver.Slot($0, isWild: options.isWild($0, vira: vira)) }
            let ten = Judge.melds(slots, repeats: repeats)
            let nine = slots.indices.contains { index in
                Judge.melds(slots.enumerated().filter { $0.offset != index }.map(\.element), repeats: repeats)
            }
            let win = CachetaWin.find(hand, repeatsSuits: repeats) { options.isWild($0, vira: vira) }
            #expect((win != nil) == (ten || nine), "\(hand) vira \(vira)")
            #expect((win?.usesTen ?? false) == ten, "\(hand) vira \(vira)")
            #expect((CachetaSolver.distance(slots, repeatsSuits: repeats) == 0) == nine)
            if let win {
                wins += 1
                tens += win.usesTen ? 1 : 0
                #expect(Set(win.melds.flatMap { $0 } + (win.spare.map { [$0] } ?? [])) == Set(hand))
                for meld in win.melds {
                    #expect(Judge.isMeld(meld.map { .init($0, isWild: options.isWild($0, vira: vira)) }, repeats: repeats), "\(meld)")
                }
            }
        }
        #expect(wins > 60 && tens > 20 && wins < 390, "\(wins) \(tens)")
    }

    /// A distância diz mesmo quantas trocas faltam: 1 se e só se alguma carta leva à batida.
    @Test func distanceOneMeansOneCardAway() {
        var random = SeededGenerator(seed: 8)
        var counts = [0, 0]
        for round in 0..<60 {
            let hand = Self.hand(&random, swaps: 1 + round % 2, count: 9)
            let vira = random.element(of: [Card].decks())!
            let slots = hand.map { CachetaSolver.Slot($0, isWild: Options.standard.isWild($0, vira: vira)) }
            let distance = CachetaSolver.distance(slots)
            #expect((distance == 0) == Judge.melds(slots))
            guard distance > 0 else { continue }
            let helps = [Card].decks().contains { card in
                let ten = slots + [CachetaSolver.Slot(card, isWild: Options.standard.isWild(card, vira: vira))]
                return ten.indices.contains { index in Judge.melds(ten.enumerated().filter { $0.offset != index }.map(\.element)) }
            }
            #expect(helps == (distance == 1), "\(hand) vira \(vira) \(distance)")
            counts[helps ? 0 : 1] += 1
        }
        #expect(counts.allSatisfy { $0 > 5 }, "\(counts)")
    }

    /// Uma carta a mais nunca afasta da batida, e trocar uma muda a distância em no máximo um.
    @Test func distanceMovesOneStepAtATime() {
        var random = SeededGenerator(seed: 21)
        for _ in 0..<300 {
            let deck = random.shuffled([Card].decks(2)).prefix(11).map {
                CachetaSolver.Slot($0, isWild: Options.standard.isWild($0, vira: Card(.five, .hearts)))
            }
            let nine = CachetaSolver.distance(Array(deck.prefix(9))), ten = CachetaSolver.distance(Array(deck.prefix(10)))
            #expect(ten <= nine && ten >= nine - 1 && (0...8).contains(nine))
        }
    }

    /// Os jogos prontos são jogos de verdade, sem carta repetida, e cobrem tudo quando a mão bate.
    @Test func readyMeldsAreMelds() throws {
        var random = SeededGenerator(seed: 13)
        for round in 0..<200 {
            var state = try CachetaRules.newGame(options: .standard, seed: UInt64(round))
            state.hands[0] = Self.hand(&random, swaps: round % 5, count: 9)
            let melds = state.readyMelds(for: 0), used = melds.flatMap { $0 }
            #expect(Set(used).count == used.count && used.allSatisfy(state.hands[0].contains))
            #expect(melds.allSatisfy { Judge.isMeld($0.map { .init($0, isWild: state.isWild($0)) }) })
            let slots = state.hands[0].map { CachetaSolver.Slot($0, isWild: state.isWild($0)) }
            #expect((used.count == 9) == Judge.melds(slots))
        }
    }

    @Test func arrangesTheWildInPlace() {
        func order(_ text: String, wild: String) -> String {
            let hand = cards(text), wildCard = cards(wild)[0]
            return CachetaWin.arrange(hand.map { ($0, $0 == wildCard) }).map(\.description).joined(separator: " ")
        }
        #expect(order("7h 5h 9c", wild: "9c") == "5♥ 9♣ 7♥")
        #expect(order("Ah Kh 9c", wild: "9c") == "9♣ K♥ A♥")
        #expect(order("2h Ah 9c", wild: "9c") == "A♥ 2♥ 9♣")
        #expect(order("5s 5c 9c", wild: "9c") == "5♣ 5♠ 9♣")
        #expect(order("8c 7c 9c", wild: "9c") == "7♣ 8♣ 9♣")
    }
}
