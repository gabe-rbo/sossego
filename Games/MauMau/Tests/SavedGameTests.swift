import Foundation
import SuiteCore
import Testing
import MauMauRules

/// O que a versão 0.1.0 escreveu continua valendo, e ela só entra em salas cujas regras conhece.
@Suite struct SavedGameTests {
    /// Regras que vieram depois da versão 0.1.0, uma de cada vez.
    private static let newRules: [MauMauOptions] =
        [MauMauOptions(deckKind: .short), .init(ace: .again), .init(ace: .plain), .init(eightSkips: true),
         .init(queenReverses: false), .init(jackOnJack: false)]

    @Test func anOldMatchGoesOn() throws {
        let match = try Match<MauMauRules>(decoding: Data(oldMatch.utf8), game: "maumau")
        #expect(match.cursor == 8 && match.status == .playing)
        let again = try Match<MauMauRules>(decoding: match.encoded(game: "maumau"), game: "maumau")
        #expect(again.state == match.state && again.options == match.options)
    }

    @Test func rulesAreKept() throws {
        for rules in Self.newRules + [MauMauOptions(), .init(players: 3, jokers: true)] {
            #expect(try JSONDecoder().decode(MauMauOptions.self, from: JSONEncoder().encode(rules)) == rules)
        }
    }

    /// A versão antiga exige este campo: sem ele, recusa a sala em vez de jogar com outras regras.
    @Test func anOldComputerReadsOnlyTheRulesItKnows() throws {
        func isReadable(_ rules: MauMauOptions) throws -> Bool {
            let fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(rules)) as? [String: Any]
            return fields?["level"] != nil
        }
        for rules in Self.newRules { #expect(try !isReadable(rules)) }
        for rules in [MauMauOptions(), .init(players: 3, jokers: true)] { #expect(try isReadable(rules)) }
    }
}

private let oldMatch = #"""
{"content":{"cursor":8,"entries":[{"author":"computer","move":{"play":{"_0":51,"announces":false}}},{"author":"computer","move":{"play":{"_0":40,"announces":false}}},{"author":"human","move":{"play":{"_0":41,"announces":false}}},{"author":"computer","move":{"play":{"_0":2,"announces":false}}},{"author":"computer","move":{"play":{"_0":36,"announces":false,"suit":3}}},{"author":"computer","move":{"draw":{}}},{"author":"human","move":{"play":{"_0":77,"announces":false,"suit":3}}},{"author":"computer","move":{"play":{"_0":47,"announces":false}}}],"initial":{"direction":1,"events":[],"hands":[[8,93,32,38,78,13,77,41,21],[11,47,28,97,75,31,9,27,2],[56,36,5,68,101,72,94,51,87],[88,57,70,17,80,40,0,73,7]],"hasDrawn":false,"lacks":[null,null,null,null],"options":{"announces":false,"draw":"one","endsOnSpecial":false,"handSize":9,"jokers":false,"length":"fifty","level":"casual","nines":true,"players":4,"stacks":false},"pending":0,"phase":"play","pile":[46],"points":[50,50,50,50],"random":{"s0":9724758118056028217,"s1":5236745953555520173,"s2":648098169755910824,"s3":2471585467800799426},"roundNumber":1,"starter":2,"stock":[49,26,15,55,35,34,96,64,91,62,16,3,65,43,79,84,102,100,4,12,95,6,99,83,82,92,45,71,42,29,33,89,59,14,44,66,105,63,22,90,25,23,54,24,67,10,58,103,37,85,20,98,86,76,74,60,81,39,48,1,104,30,61,19,69,50,18],"suit":3,"turn":2,"viewer":0},"options":{"announces":false,"draw":"one","endsOnSpecial":false,"handSize":9,"jokers":false,"length":"fifty","level":"casual","nines":true,"players":4,"stacks":false},"seed":162},"format":1,"game":"maumau","rulesVersion":1}
"""#
