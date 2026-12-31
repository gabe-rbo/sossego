import Foundation
import SuiteCore
import Testing
import CachetaRules

/// O que a versão 0.1.0 escreveu continua valendo, e ela só entra em salas cujas regras conhece.
@Suite struct SavedGameTests {
    /// Regras que vieram depois da versão 0.1.0, uma de cada vez.
    private static let newRules: [CachetaOptions] =
        [CachetaOptions(wild: .deuces), .init(jokers: true), .init(repeatsSuits: true), .init(allowsRunning: true)]

    @Test func anOldMatchGoesOn() throws {
        let match = try Match<CachetaRules>(decoding: Data(oldMatch.utf8), game: "cacheta")
        #expect(match.cursor == 8 && match.status == .playing)
        let again = try Match<CachetaRules>(decoding: match.encoded(game: "cacheta"), game: "cacheta")
        #expect(again.state == match.state && again.options == match.options)
    }

    @Test func rulesAreKept() throws {
        for rules in Self.newRules + [CachetaOptions(), .init(players: 3, wild: .anySuit)] {
            #expect(try JSONDecoder().decode(CachetaOptions.self, from: JSONEncoder().encode(rules)) == rules)
        }
    }

    /// A versão antiga exige este campo: sem ele, recusa a sala em vez de jogar com outras regras.
    @Test func anOldComputerReadsOnlyTheRulesItKnows() throws {
        func isReadable(_ rules: CachetaOptions) throws -> Bool {
            let fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(rules)) as? [String: Any]
            return fields?["level"] != nil
        }
        for rules in Self.newRules { #expect(try !isReadable(rules)) }
        for rules in [CachetaOptions(), .init(players: 3, wild: .anySuit)] { #expect(try isReadable(rules)) }
    }
}

private let oldMatch = #"""
{"content":{"cursor":8,"entries":[{"author":"human","move":{"drawStock":{}}},{"author":"human","move":{"discard":{"_0":50}}},{"author":"computer","move":{"drawStock":{}}},{"author":"computer","move":{"discard":{"_0":17}}},{"author":"computer","move":{"takeDiscard":{}}},{"author":"computer","move":{"discard":{"_0":59}}},{"author":"human","move":{"drawStock":{}}},{"author":"human","move":{"discard":{"_0":48}}}],"initial":{"claimants":[],"handNumber":1,"hands":[[41,50,21,48,86,73,36,94,46],[95,30,17,31,61,16,8,76,101],[59,64,58,1,6,104,27,5,69]],"lives":[5,5,5],"options":{"claimsOutOfTurn":false,"discardedWildIsPlain":false,"level":"forte","lives":5,"players":3,"tenCardsCostTwo":false,"wild":"none"},"phase":"draw","pickups":[[],[],[]],"pile":[],"plain":[],"random":{"s0":6202262158029970989,"s1":9010863142896145086,"s2":12022886892864340654,"s3":12471569467513779991},"starter":0,"stock":[57,96,22,24,90,103,99,13,49,3,72,39,60,9,33,74,87,26,45,2,67,79,19,75,82,42,93,11,92,105,40,55,34,70,54,47,98,43,28,65,51,97,78,63,44,85,4,12,84,71,56,23,7,25,89,102,35,0,88,29,32,91,15,68,18,10,83,77,37,62,80,14,38,81,100,66],"turn":0,"vira":20},"options":{"claimsOutOfTurn":false,"discardedWildIsPlain":false,"level":"forte","lives":5,"players":3,"tenCardsCostTwo":false,"wild":"none"},"seed":96},"format":1,"game":"cacheta","rulesVersion":1}
"""#
