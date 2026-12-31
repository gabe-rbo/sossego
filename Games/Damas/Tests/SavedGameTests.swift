import Foundation
import SuiteCore
import Testing
import DamasRules

/// O que a versão 0.1.0 escreveu continua valendo, e ela só entra em salas cujas regras conhece.
@Suite struct SavedGameTests {
    /// Regras que vieram depois da versão 0.1.0, uma de cada vez.
    private static let newRules: [DamasRuleSet] =
        [DamasRuleSet.giveaway]

    @Test func anOldMatchGoesOn() throws {
        let match = try Match<DamasRules>(decoding: Data(oldMatch.utf8), game: "damas")
        #expect(match.cursor == 8 && match.status == .playing)
        let again = try Match<DamasRules>(decoding: match.encoded(game: "damas"), game: "damas")
        #expect(again.state == match.state && again.options == match.options)
    }

    @Test func rulesAreKept() throws {
        for rules in Self.newRules + [DamasRuleSet(), .russian] {
            #expect(try JSONDecoder().decode(DamasRuleSet.self, from: JSONEncoder().encode(rules)) == rules)
        }
    }

    /// A versão antiga exige este campo: sem ele, recusa a sala em vez de jogar com outras regras.
    @Test func anOldComputerReadsOnlyTheRulesItKnows() throws {
        func isReadable(_ rules: DamasRuleSet) throws -> Bool {
            let fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(rules)) as? [String: Any]
            return fields?["mandatoryCapture"] != nil
        }
        for rules in Self.newRules { #expect(try !isReadable(rules)) }
        for rules in [DamasRuleSet(), .russian] { #expect(try isReadable(rules)) }
    }
}

private let oldMatch = #"""
{"content":{"cursor":8,"entries":[{"author":"human","move":{"captured":0,"origin":20,"promotes":false,"target":16}},{"author":"computer","move":{"captured":0,"origin":10,"promotes":false,"target":14}},{"author":"human","move":{"captured":0,"origin":24,"promotes":false,"target":20}},{"author":"computer","move":{"captured":0,"origin":8,"promotes":false,"target":12}},{"author":"human","move":{"captured":0,"origin":16,"promotes":false,"target":13}},{"author":"computer","move":{"captured":8192,"origin":9,"promotes":false,"target":16}},{"author":"human","move":{"captured":65536,"origin":20,"promotes":false,"target":13}},{"author":"computer","move":{"captured":0,"origin":5,"promotes":false,"target":9}}],"initial":{"humanColor":0,"lastRoute":[],"opponent":{"computer":{"_0":"casual"}},"position":{"endgamePlies":0,"kingPlies":0,"pieces":"W:W21,22,23,24,25,26,27,28,29,30,31,32:B1,2,3,4,5,6,7,8,9,10,11,12","rules":{"crownsMidCapture":false,"darkStarts":false,"flyingKings":true,"kingMoveLimit":20,"loneKingLimit":0,"majorityCapture":true,"mandatoryCapture":true,"menCaptureBackward":true,"shortEndgames":true,"side":8}},"previousKeys":[]},"options":{"humanColor":"white","opponent":{"computer":{"_0":"casual"}},"rules":{"crownsMidCapture":false,"darkStarts":false,"flyingKings":true,"kingMoveLimit":20,"loneKingLimit":0,"majorityCapture":true,"mandatoryCapture":true,"menCaptureBackward":true,"shortEndgames":true,"side":8}},"seed":52},"format":1,"game":"damas","rulesVersion":1}
"""#
