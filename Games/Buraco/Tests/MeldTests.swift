@testable import BuracoRules
import CardCore
import SuiteCore
import Testing

/// Força bruta independente: tenta cada carta como curinga e cada posição inicial.
private func bruteForce(_ cards: [Card], options: Options) -> (valid: Bool, clean: Bool) {
    guard cards.count >= 3 else { return (false, false) }
    if options.twosFormSets, cards.allSatisfy({ $0.rank == .two }) { return (true, true) }
    func fits(_ group: [Card], wildCount: Int) -> Bool {
        // Trinca: sem contar o curinga, todas do mesmo valor permitido.
        if group.count >= 2, group.allSatisfy({ !$0.isJoker && $0.rank == group[0].rank }), let rank = group[0].rank {
            let allowed: [Rank] = switch options.sets {
            case .none: []
            case .aces: [.ace]
            case .acesAndKings: [.ace, .king]
            case .any: Rank.allCases.filter { $0 != .two }
            }
            if allowed.contains(rank) { return true }
        }
        // Sequência: as posições low... precisam ser cobertas, menos `wildCount` delas.
        for suit in Suit.allCases where group.allSatisfy({ $0.suit == suit }) {
            let length = group.count + wildCount
            guard length <= 14, group.contains(where: { $0.rank != .two }) else { continue }
            for low in 1...(15 - length) {
                var need = Array(low..<(low + length)).map { $0 == 14 ? 1 : $0 }
                let covered = group.allSatisfy { card in
                    guard let index = need.firstIndex(of: card.rank!.rawValue) else { return false }
                    need.remove(at: index)
                    return true
                }
                if covered { return true }
            }
        }
        return false
    }
    let clean = fits(cards, wildCount: 0)
    let dirty = cards.indices.contains { index in
        guard cards[index].isJoker || cards[index].rank == .two else { return false }
        var rest = cards
        rest.remove(at: index)
        return fits(rest, wildCount: 1)
    }
    return (clean || dirty, clean)
}

@Suite struct MeldTests {
    @Test func agreesWithBruteForce() {
        var random = SeededGenerator(seed: 11)
        let deck = [Card].decks(2, jokersPerDeck: 2)
        var valid = 0
        for sets in Options.SetRule.allCases {
            let options = Options(sets: sets, twosFormSets: sets == .none || sets == .any)
            for _ in 0..<60_000 {
                // Poucos naipes e valores vizinhos, para que muitas amostras formem jogo.
                let suit = Suit.allCases[random.int(below: 4)]
                let low = random.int(below: 13) + 1, width = 2 + random.int(below: 12)
                let rank = Rank(rawValue: random.int(below: 13) + 1)!
                let isSet = random.chance(1, in: 3)
                let pool = deck.filter { card in
                    if card.isJoker || card.rank == .two { return random.chance(1, in: 6) }
                    if isSet { return card.rank == rank }
                    let value = card.rank!.rawValue
                    return card.suit == suit && ((low...(low + width)).contains(value) || (value == 1 && low + width > 13))
                }
                let size = min(pool.count, 3 + random.int(below: 13))
                // Metade das amostras sem repetir posições, senão as sequências longas quase nunca valem.
                var sample = Array(random.shuffled(pool).prefix(size))
                if random.chance(1, in: 2) {
                    var seen = Set<Int>()
                    sample = sample.filter { $0.isJoker || $0.rank == .ace || seen.insert($0.id % 54).inserted }
                }
                let expected = bruteForce(sample, options: options)
                let meld = Meld.arrange(sample, options: options)
                #expect((meld != nil) == expected.valid, "\(sample)")
                if let meld {
                    valid += 1
                    #expect(meld.isClean == expected.clean, "\(sample)")
                    #expect(Set(meld.cards) == Set(sample) && meld.cards.count == sample.count)
                }
            }
        }
        #expect(valid > 10_000)
    }

    @Test func acesPlayLowAndHighButNeverWrap() {
        func arrange(_ text: String) -> Meld? { Meld.arrange(cards(text), options: .stbl) }
        #expect(arrange("Ah 2h 3h")?.isClean == true)
        #expect(arrange("Qh Kh Ah")?.low == 12)
        #expect(arrange("Kh Ah 3h") == nil)
        #expect(arrange("Ah Ah' 2h 3h") == nil)
        let full = arrange("Ah 3h 4h 5h 6h 7h 8h 9h 10h Jh Qh Kh Ah' 2h")
        #expect(full?.bonus(.stbl) == 1000)
        #expect(arrange("3h 4h 5h 6h 7h 8h 9h 10h Jh Qh Kh Ah 2h")?.bonus(.stbl) == 500)
        #expect(arrange("Ah 3h 4h 5h 6h 7h 8h 9h 10h Jh Qh Kh Ah' 2h *") == nil)
    }

    @Test func onlyOneWildPerMeldAndTheTwoOfTheSuitCanBeNatural() {
        #expect(Meld.arrange(cards("5h 2c 2d"), options: .closed) == nil)
        #expect(Meld.arrange(cards("5h 6h 2h"), options: .closed)?.isClean == false)
        #expect(Meld.arrange(cards("2h 3h 4h"), options: .closed)?.isClean == true)
        let both = Meld.arrange(cards("2h 3h 5h *"), options: .closed)
        #expect(both?.cards == cards("2h 3h * 5h") && both?.isClean == false)
        #expect(Meld.arrange(cards("2h 2c 2d"), options: .closed) == nil)
    }

    @Test func theWildAtAnEndMovesWhenTheSequenceGrows() throws {
        let meld = try #require(Meld.arrange(cards("5h 6h 2c"), options: .stbl))
        #expect(meld.cards == cards("5h 6h 2c"))
        #expect(meld.adding(cards("7h"), options: .stbl)?.cards == cards("5h 6h 7h 2c"))
        #expect(meld.adding(cards("4h"), options: .stbl)?.cards == cards("4h 5h 6h 2c"))
        #expect(meld.adding(cards("9h"), options: .stbl) == nil)
    }

    @Test func aTwoCanTurnNaturalOnlyWhenTheRuleIsOn() throws {
        for isOn in [true, false] {
            var options = Options.stbl
            options.twosCanTurnNatural = isOn
            let dirty = try #require(Meld.arrange(cards("4h 5h 2h 7h"), options: options))
            #expect(!dirty.isClean)
            let grown = dirty.adding(cards("6h 3h"), options: options)
            #expect(grown?.isClean == isOn)
            #expect(grown?.cards.count == 6)
        }
    }

    @Test func twosFormTheirOwnSetOnlyWhenTheRuleIsOn() throws {
        let twos = cards("2h 2c 2d")
        #expect(Meld.arrange(twos, options: .closed) == nil)
        let options = Options(sets: .none, twosFormSets: true)
        let meld = try #require(Meld.arrange(twos, options: options))
        #expect(meld.isClean && meld.bonus(options) == 0 && meld.adding(cards("3h"), options: options) == nil)
        #expect(meld.adding(cards("*"), options: options) == nil)
        let canastra = try #require(meld.adding(cards("2s 2h' 2c' 2d'"), options: options))
        #expect(canastra.isClean && canastra.bonus(options) == 1000 && canastra.allowsGoingOut(options))
        #expect(MeldFinder.newMelds(in: cards("2h 5c 2c Kd 2d 2s"), options: options).contains { $0.count == 4 })
    }

    /// O que a tela mostra ao lado do curinga.
    @Test func tellsWhichCardTheWildStandsFor() {
        func stands(_ text: String) -> String? {
            let wild = Meld.arrange(cards(text), options: .closed)?.wildStandsFor
            return wild.map { $0.rank.symbol + ($0.suit.map { " \($0.name)" } ?? "") }
        }
        #expect(stands("5h 6h 2c 8h") == "7 copas")
        #expect(stands("5h 6h *") == "7 copas")
        #expect(stands("Qh Kh 2h") == "A copas")
        #expect(stands("Kh Ah *") == "Q copas")
        #expect(stands("2h 3h * 5h") == "4 copas")
        #expect(stands("9h 9c 2h") == "9")
        #expect(stands("2h 3h 4h") == nil)
    }

    @Test func setsFollowTheRule() {
        func allowed(_ text: String, _ rule: Options.SetRule) -> Bool {
            Meld.arrange(cards(text), options: Options(sets: rule)) != nil
        }
        #expect(Options.SetRule.allCases.map { allowed("Ah Ac Ad", $0) } == [false, true, true, true])
        #expect(Options.SetRule.allCases.map { allowed("Kh Kc *", $0) } == [false, false, true, true])
        #expect(Options.SetRule.allCases.map { allowed("9h 9c 9h'", $0) } == [false, false, false, true])
        #expect(!allowed("9h 9c 2h *", .any))
    }

    @Test func canastraBonuses() {
        func bonus(_ text: String, _ options: Options = .closed) -> Int? {
            Meld.arrange(cards(text), options: options)?.bonus(options)
        }
        #expect(bonus("3h 4h 5h 6h 7h 8h") == 0)
        #expect(bonus("3h 4h 5h 6h 7h 8h 9h") == 200)
        #expect(bonus("3h 4h 5h 6h 7h 8h 2c") == 100)
        #expect(bonus("9h 9c 9d 9s 9h' 9c' 9d'") == 200)
        let thirteen = "Ah 2h 3h 4h 5h 6h 7h 8h 9h 10h Jh Qh Kh"
        #expect(bonus(thirteen) == 500)
        #expect(bonus(thirteen, Options(bigCanastras: false)) == 200)
        #expect(bonus("3h 4h 5h 6h 7h 8h 9h", Options(cleanPoints: 300)) == 300)
        #expect(bonus("3h 4h 5h 6h 7h 8h 2c", Options(dirtyPoints: 150, cleanPoints: 300)) == 150)
        let eight = "9h 9c 9d 9s 9h' 9c' 9d' 9s'"
        #expect([false, true].map { bonus(eight, Options(fullSetIsBig: $0)) } == [200, 1000])
        #expect(bonus("9h 9c 9d 9s 9h' 9c' 9d' 2c", Options(fullSetIsBig: true)) == 100)
        #expect(bonus("Ah * 3h 4h 5h 6h 7h 8h 9h 10h Jh Qh Kh") == 100)
    }
}
