import BuracoRules
import CardCore
import Foundation
import SuiteCore
import Testing

/// Arquivos escritos pela versão 0.1.0, antes das regras novas.
@Suite struct SavedGameTests {
    private func oldOptions(_ jokers: String, _ morto: Bool, _ vulnerable: Bool) -> Data {
        Data("""
        {"twoPoints":10,"bigCanastras":false,"pile":"closed","target":3000,"pileFitsMelds":true,"vulnerable":\(vulnerable),
        "jokers":"\(jokers)","mortoPenalty":\(morto),"level":"forte","sets":"aces","goingOut":"clean","goingOutPoints":50,
        "twosCanTurnNatural":true,"mustDiscardToGoOut":true,"table":"pairs"}
        """.utf8)
    }

    @Test func oldOptionsKeepTheirMeaning() throws {
        let read = try JSONDecoder().decode(Options.self, from: oldOptions("fifty", false, true))
        #expect(read == Options(
            table: .pairs, level: .forte, target: .standard, sets: .aces, goingOut: .clean, mustDiscardToGoOut: true,
            mortoPenalty: .never, openingMinimum: 75, jokerPoints: 50, bigCanastras: false, goingOutPoints: 50))
        let plain = try JSONDecoder().decode(Options.self, from: oldOptions("none", true, false))
        #expect(plain.jokerCount == 0 && plain.mortoPenalty == .ifOtherTook && plain.openingMinimum == 0)
    }

    /// Uma partida antiga continua de onde parou, com as mesmas cartas.
    @Test func anOldMatchGoesOn() throws {
        var match = try Match<BuracoRules>(decoding: Data(oldMatch.utf8), game: "buraco")
        #expect(match.options == Options(table: .pairs, level: .mestre, pile: .open))
        #expect(match.cursor == 15 && match.state.turn == 0 && match.state.phase == .play)
        #expect(match.state.melds.map(\.count) == [1, 2])
        let isAccepted = match.play(.discard(match.state.hands[0][0]))
        #expect(isAccepted)
        let again = try Match<BuracoRules>(decoding: match.encoded(game: "buraco"), game: "buraco")
        #expect(again.state == match.state)
    }

    @Test(arguments: everyVariant) func newOptionsAreKept(options: Options) throws {
        #expect(try JSONDecoder().decode(Options.self, from: JSONEncoder().encode(options)) == options)
    }

    /// Quem ainda tem a versão antiga só entra em uma mesa cujas regras ela conhece.
    @Test func anOldComputerReadsOnlyTheTablesItKnows() throws {
        /// As opções como a versão 0.1.0 as declara.
        struct Old: Decodable {
            enum Jokers: String, Decodable { case none, twenty, fifty }
            enum Target: Int, Decodable { case singleHand = 0, short = 1500, standard = 3000, long = 5000 }
            var target: Target, jokers: Jokers, twoPoints: Int, goingOutPoints: Int, mortoPenalty: Bool, vulnerable: Bool
        }
        func old(_ options: Options) -> Old? { try? JSONDecoder().decode(Old.self, from: JSONEncoder().encode(options)) }
        for options in [Options.closed, .stbl, .open] { #expect(old(options)?.jokers == .twenty) }
        var twosOnly = Options.withoutJokers
        twosOnly.pileNeedsHandCard = false
        let known = try #require(old(twosOnly))
        #expect(known.jokers == .none && known.twoPoints == 15 && known.vulnerable && known.mortoPenalty)
        #expect(old(Options(mortoPenalty: .never, jokerPoints: 50))?.mortoPenalty == false)
        for options in [
            Options(target: .medium), Options(handSize: 13), Options(jokerCount: 2), Options(twosFormSets: true),
            Options(pileNeedsHandCard: true), .withoutJokers,
            Options(mortoPenalty: .always), Options(mortoBecomesStock: false), Options(openingMinimum: 90),
            Options(openingMinimum: 75, openingAlways: true), Options(jokerPoints: 15), Options(acePoints: 20),
            Options(dirtyPoints: 150), Options(cleanPoints: 300), Options(fullSetIsBig: true),
        ] { #expect(old(options) == nil) }
    }

    /// Uma partida gravada antes da regra do lixo continua aceitando a carta de cima sozinha.
    @Test func matchesBeforeThePileRuleKeepTheirs() throws {
        let text = String(decoding: try JSONEncoder().encode(Options.withoutJokers), as: UTF8.self)
        let earlier = text.replacingOccurrences(of: "\"pileNeedsHandCard\":true,", with: "")
            .replacingOccurrences(of: ",\"pileNeedsHandCard\":true", with: "")
        #expect(!earlier.contains("pileNeedsHandCard"))
        let read = try JSONDecoder().decode(Options.self, from: Data(earlier.utf8))
        #expect(!read.pileNeedsHandCard && read.jokerCount == 0 && read.twoPoints == 15)
    }

    @Test func refusesImpossibleRules() throws {
        let text = String(decoding: try JSONEncoder().encode(Options()), as: UTF8.self)
        let broken = text.replacingOccurrences(of: "\"handSize\":11", with: "\"handSize\":60")
        #expect(broken != text && (try? JSONDecoder().decode(Options.self, from: Data(broken.utf8))) == nil)
    }
}

private let oldMatch = #"""
{"content":{"cursor":15,"entries":[{"author":"human","move":{"draw":{}}},{"author":"human","move":{"lay":{"_0":[{"cards":[106,23,24]}]}}},{"author":"human","move":{"discard":{"_0":28}}},{"author":"computer","move":{"draw":{}}},{"author":"computer","move":{"discard":{"_0":76}}},{"author":"computer","move":{"takePile":{"_0":[]}}},{"author":"computer","move":{"lay":{"_0":[{"cards":[76],"onto":0}]}}},{"author":"computer","move":{"lay":{"_0":[{"cards":[75],"onto":0}]}}},{"author":"computer","move":{"lay":{"_0":[{"cards":[19],"onto":0}]}}},{"author":"computer","move":{"discard":{"_0":93}}},{"author":"computer","move":{"takePile":{"_0":[]}}},{"author":"computer","move":{"lay":{"_0":[{"cards":[0,67,93]}]}}},{"author":"computer","move":{"lay":{"_0":[{"cards":[90,38,107]}]}}},{"author":"computer","move":{"discard":{"_0":22}}},{"author":"human","move":{"takePile":{"_0":[]}}}],"initial":{"handNumber":1,"hands":[[103,23,80,48,88,106,43,100,28,24,63],[76,56,91,10,41,92,95,57,44,97,64],[19,75,11,93,4,29,69,73,46,21,99],[51,82,33,62,107,0,18,67,22,90,38]],"known":[[],[],[],[]],"melds":[[],[]],"mortos":[[86,101,36,79,13,35,53,94,15,6,58],[105,68,83,34,60,7,104,5,61,31,85]],"options":{"bigCanastras":true,"goingOut":"any","goingOutPoints":100,"jokers":"twenty","level":"mestre","mortoPenalty":true,"mustDiscardToGoOut":false,"pile":"open","pileFitsMelds":true,"sets":"any","table":"pairs","target":1500,"twoPoints":10,"twosCanTurnNatural":true,"vulnerable":false},"phase":"draw","pile":[],"random":{"s0":2264608993475709566,"s1":13805454253191647658,"s2":16772209801294075724,"s3":16844956872003238900},"results":[],"scores":[0,0],"starter":0,"stock":[42,66,47,1,37,17,72,2,16,50,81,84,102,59,9,27,40,74,52,55,39,20,78,96,89,8,30,70,77,65,45,26,25,71,12,14,3,32,54,49,98,87],"tookMorto":[false,false],"turn":0,"turns":[{"laid":0,"takenFromPile":0,"tookMorto":false},{"laid":0,"takenFromPile":0,"tookMorto":false},{"laid":0,"takenFromPile":0,"tookMorto":false},{"laid":0,"takenFromPile":0,"tookMorto":false}]},"options":{"bigCanastras":true,"goingOut":"any","goingOutPoints":100,"jokers":"twenty","level":"mestre","mortoPenalty":true,"mustDiscardToGoOut":false,"pile":"open","pileFitsMelds":true,"sets":"any","table":"pairs","target":1500,"twoPoints":10,"twosCanTurnNatural":true,"vulnerable":false},"seed":7018031734486011667},"format":1,"game":"buraco","rulesVersion":1}
"""#
