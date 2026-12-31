import Foundation
import SuiteCore
import Testing
import DominoRules

/// O que a versão 0.1.0 escreveu continua valendo, e ela só entra em salas cujas regras conhece.
@Suite struct SavedGameTests {
    /// Regras que vieram depois da versão 0.1.0, uma de cada vez.
    private static let newRules: [DominoOptions] =
        [DominoOptions(table: .solo), .init(scoring: .ends), .init(redeals: true)]

    @Test func anOldMatchGoesOn() throws {
        let match = try Match<DominoRules>(decoding: Data(oldMatch.utf8), game: "domino")
        #expect(match.cursor == 9 && match.status == .playing)
        let again = try Match<DominoRules>(decoding: match.encoded(game: "domino"), game: "domino")
        #expect(again.state == match.state && again.options == match.options)
    }

    @Test func rulesAreKept() throws {
        for rules in Self.newRules + [DominoOptions(), .init(table: .duel, scoring: .pips)] {
            #expect(try JSONDecoder().decode(DominoOptions.self, from: JSONEncoder().encode(rules)) == rules)
        }
    }

    /// A versão antiga exige este campo: sem ele, recusa a sala em vez de jogar com outras regras.
    @Test func anOldComputerReadsOnlyTheRulesItKnows() throws {
        func isReadable(_ rules: DominoOptions) throws -> Bool {
            let fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(rules)) as? [String: Any]
            return fields?["level"] != nil
        }
        for rules in Self.newRules { #expect(try !isReadable(rules)) }
        for rules in [DominoOptions(), .init(table: .duel, scoring: .pips)] { #expect(try isReadable(rules)) }
    }
}

private let oldMatch = #"""
{"content":{"cursor":9,"entries":[{"author":"human","move":{"play":{"_0":27,"_1":"right"}}},{"author":"computer","move":{"play":{"_0":22,"_1":"right"}}},{"author":"human","move":{"play":{"_0":1,"_1":"right"}}},{"author":"computer","move":{"play":{"_0":10,"_1":"right"}}},{"author":"human","move":{"play":{"_0":13,"_1":"right"}}},{"author":"computer","move":{"play":{"_0":9,"_1":"right"}}},{"author":"human","move":{"play":{"_0":24,"_1":"left"}}},{"author":"computer","move":{"play":{"_0":8,"_1":"right"}}},{"author":"human","move":{"play":{"_0":23,"_1":"right"}}}],"initial":{"events":[],"hands":[[23,0,6,24,13,1,27],[9,10,3,22,8,17,2]],"line":{"firstIndex":0,"placed":[]},"openedByRule":true,"openingTile":27,"options":{"blockedCount":"player","blockedTie":"nobody","length":"short","level":"mestre","opener":"winner","scoring":"pips","stock":"drawOne","table":"duel"},"phase":"play","random":{"s0":4420087963402815421,"s1":12078307425625109301,"s2":14341410201634344190,"s3":7114501290892947540},"roundNumber":1,"scores":[0,0],"stock":[20,26,19,21,16,15,7,25,14,4,5,11,12,18],"turn":0},"options":{"blockedCount":"player","blockedTie":"nobody","length":"short","level":"mestre","opener":"winner","scoring":"pips","stock":"drawOne","table":"duel"},"seed":69},"format":1,"game":"domino","rulesVersion":1}
"""#
