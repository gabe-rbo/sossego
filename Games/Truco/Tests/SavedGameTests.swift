import Foundation
import SuiteCore
import Testing
import TrucoRules

/// O que a versão 0.1.0 escreveu continua valendo, e ela só entra em salas cujas regras conhece.
@Suite struct SavedGameTests {
    /// Regras que vieram depois da versão 0.1.0, uma de cada vez.
    private static let newRules: [TrucoOptions] =
        [TrucoOptions(ladder: .mineiraNoveOito), .init(tieLead: .firstTier), .init(length: .bestOfThree),
         .init(threeAndHalf: true), .init(hasSpecialHand: false)]

    @Test func anOldMatchGoesOn() throws {
        let match = try Match<TrucoRules>(decoding: Data(oldMatch.utf8), game: "truco")
        #expect(match.cursor == 8 && match.status == .playing)
        let again = try Match<TrucoRules>(decoding: match.encoded(game: "truco"), game: "truco")
        #expect(again.state == match.state && again.options == match.options)
    }

    @Test func rulesAreKept() throws {
        for rules in Self.newRules + [TrucoOptions(), .init(ladder: .paulista, tieLead: .tier, length: .single)] {
            #expect(try JSONDecoder().decode(TrucoOptions.self, from: JSONEncoder().encode(rules)) == rules)
        }
    }

    /// A versão antiga exige este campo: sem ele, recusa a sala em vez de jogar com outras regras.
    @Test func anOldComputerReadsOnlyTheRulesItKnows() throws {
        func isReadable(_ rules: TrucoOptions) throws -> Bool {
            let fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(rules)) as? [String: Any]
            return fields?["level"] != nil
        }
        for rules in Self.newRules { #expect(try !isReadable(rules)) }
        for rules in [TrucoOptions(), .init(ladder: .paulista, tieLead: .tier, length: .single)] { #expect(try isReadable(rules)) }
    }
}

private let oldMatch = #"""
{"content":{"cursor":8,"entries":[{"author":"computer","move":{"raise":{}}},{"author":"human","move":{"run":{}}},{"author":"human","move":{"nextHand":{}}},{"author":"human","move":{"play":{"_0":1,"covered":false}}},{"author":"computer","move":{"play":{"_0":0,"covered":false}}},{"author":"computer","move":{"play":{"_0":1,"covered":false}}},{"author":"human","move":{"play":{"_0":0,"covered":false}}},{"author":"human","move":{"play":{"_0":0,"covered":false}}}],"initial":{"calls":[],"habits":[{"faced":0,"hands":1,"raisedHands":0,"ran":0},{"faced":0,"hands":1,"raisedHands":0,"ran":0}],"handNumber":1,"hands":[[13,23,0],[39,28,51]],"options":{"allTied":"first","allowsCovered":false,"deck":"clean","isIronBlind":true,"ladder":"mineira","level":"forte","manilhas":"vira","showsPartner":true,"table":"duel","tieLead":"tier"},"phase":"play","random":{"s0":13005713653365346122,"s1":1164076839986051837,"s2":9962892124316013022,"s3":16826700647101928043},"rest":[50,49,10,11,24,36,26,40,15,1,37,25,2,41,38,14,12],"scores":[0,0],"specialTeams":[],"starter":1,"step":0,"tricks":[{"leader":1,"plays":[]}],"turn":1,"vira":27},"options":{"allTied":"first","allowsCovered":false,"deck":"clean","isIronBlind":true,"ladder":"mineira","level":"forte","manilhas":"vira","showsPartner":true,"table":"duel","tieLead":"tier"},"seed":245},"format":1,"game":"truco","rulesVersion":1}
"""#
