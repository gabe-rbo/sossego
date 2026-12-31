import Foundation
import SuiteCore
import Testing
@testable import VeredasRules

/// O que as versões anteriores escreveram continua valendo, e a 0.1.0 só entra em salas cujas regras conhece.
@Suite struct SavedGameTests {
    /// Regras que vieram depois da versão 0.1.0, uma de cada vez e juntas.
    private static let newRules: [Options] =
        [Options(hasRiver: true), Options(hasHummingbird: true), Options(hasExtraWoods: true), .complete]

    private func fields(_ value: some Encodable) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
    }

    /// Continua de onde parou e vai até o fim, sem rio, beija-flor nem peças a mais.
    @Test func anOldMatchGoesOnUnderItsRules() throws {
        var match = try Match<VeredasRules>(decoding: Data(oldMatch.utf8), game: "veredas")
        #expect(match.options == .light && match.state.options == .light)
        #expect(match.cursor == 12 && match.state.table.scores == [3, 0] && match.state.table.flags == [5, 2])
        #expect(!match.state.table.hasBirdInHand(0) && match.state.table.perch(of: 0) == nil)
        let again = try Match<VeredasRules>(decoding: match.encoded(game: "veredas"), game: "veredas")
        #expect(again.state == match.state && again.options == match.options)
        var random = SeededGenerator(seed: 1)
        while let move = anyMove(match.state, &random) {
            let isLegal = match.play(move)
            try #require(isLegal && move.flight == nil)
        }
        #expect(match.status.isFinished)
        #expect(match.state.land.tiles.allSatisfy { $0.tile.river == 0 && !$0.tile.hasGarden && !$0.tile.isExtraWoods })
    }

    @Test(arguments: everyVariant) func rulesAreKept(options: Options) throws {
        #expect(try JSONDecoder().decode(Options.self, from: JSONEncoder().encode(options)) == options)
    }

    /// A versão antiga exige este campo: sem ele, recusa a sala em vez de jogar com outras regras.
    @Test func anOldComputerReadsOnlyTheRulesItKnows() throws {
        for rules in Self.newRules { #expect(try fields(rules)["length"] == nil) }
        for rules in [Options.classic, .light, .strict] {
            #expect(try fields(rules)["length"] != nil)
            // A mesa também sai como ela a conhece: quatro tipos de região por jogador, e nenhum pouso.
            let table = try fields(VeredasTable(options: rules))
            #expect((table["tally"] as? [Int])?.count == 4 * rules.players && table["perches"] == nil)
        }
    }

    /// Uma versão intermediária escreveu os arquivos com o número 2.
    @Test func filesNumberedTwoAreRead() throws {
        let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: "veredas-\(UUID())"))
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let options = Options(length: .short, hasRiver: true, hasHummingbird: true, hasExtraWoods: true)
        try store.write(Data(matchNumberedTwo.utf8), for: "veredas")
        try store.preferences.write(Data(optionsNumberedTwo.utf8), for: "veredas")
        // Repetir não muda mais nada.
        for _ in 0..<2 {
            VeredasSaves.renumber(in: store, game: "veredas")
            let match = try Match<VeredasRules>(decoding: #require(store.read("veredas")), game: "veredas")
            #expect(match.options == options && match.cursor == 18 && match.state.table.scores == [6, 0])
            #expect(match.state.table.perch(of: match.state.turn) != nil)
            let again = try Match<VeredasRules>(decoding: match.encoded(game: "veredas"), game: "veredas")
            #expect(again.state == match.state)
            #expect(store.savedOptions(for: "veredas", rulesVersion: VeredasRules.rulesVersion) == options)
        }
    }

    @Test func othersFilesStayAsTheyAre() throws {
        let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: "veredas-\(UUID())"))
        defer { try? FileManager.default.removeItem(at: store.directory) }
        VeredasSaves.renumber(in: store, game: "veredas")
        #expect(store.savedGames().isEmpty)
        for text in [oldMatch, "quebrado", #"{"rulesVersion":3}"#] {
            try store.write(Data(text.utf8), for: "veredas")
            VeredasSaves.renumber(in: store, game: "veredas")
            #expect(store.read("veredas") == Data(text.utf8))
        }
    }

    @Test func refusesAnImpossibleTable() throws {
        let text = String(decoding: try JSONEncoder().encode(VeredasTable(options: .classic)), as: UTF8.self)
        for (good, bad) in [("\"players\":2", "\"players\":-1"), ("\"scores\":[0,0]", "\"scores\":[0]"),
                            ("\"tally\":[0,", "\"tally\":[")] {
            let broken = text.replacing(good, with: bad)
            #expect(broken != text && (try? JSONDecoder().decode(VeredasTable.self, from: Data(broken.utf8))) == nil)
        }
    }
}

private let oldMatch = #"""
{"format":1,"rulesVersion":1,"content":{"seed":7,"options":{"opponent":{"computer":{"_0":"casual"}},"flags":6,"players":2,"halvesSmallForests":false,"length":"short","scoresUnfinished":true,"scoresMeadows":false},"initial":{"current":6,"discarded":[],"turn":1,"table":{"tally":[0,0,0,0,0,0,0,0],"scores":[0,0],"options":{"halvesSmallForests":false,"opponent":{"computer":{"_0":"casual"}},"players":2,"scoresUnfinished":true,"scoresMeadows":false,"flags":6,"length":"short"},"flags":[6,6],"events":[],"land":{"flags":[],"tiles":[{"point":{"row":0,"column":0},"kind":18,"rotation":0}]}},"bag":[28,19,8,11,31,5,10,12,13,18,5,17,15,4,24,20,33,26,1,5,12,5,0,2,13,4,21,9,15,16,25,6,4,10,7,16,18,14,11,4,8,3,1,22,29,29,23]},"cursor":12,"entries":[{"author":"human","move":{"claim":1,"rotation":3,"point":{"row":1,"column":0}}},{"author":"human","move":{"rotation":0,"point":{"row":1,"column":1}}},{"author":"human","move":{"claim":0,"rotation":3,"point":{"row":-1,"column":0}}},{"author":"human","move":{"rotation":1,"point":{"row":-2,"column":0}}},{"author":"human","move":{"rotation":1,"point":{"row":1,"column":2}}},{"author":"human","move":{"claim":0,"rotation":3,"point":{"row":0,"column":-1}}},{"author":"human","move":{"rotation":2,"point":{"row":-1,"column":1}}},{"author":"human","move":{"rotation":0,"point":{"row":2,"column":2}}},{"author":"human","move":{"claim":0,"rotation":0,"point":{"row":0,"column":-2}}},{"author":"human","move":{"rotation":3,"point":{"row":3,"column":2}}},{"author":"human","move":{"claim":3,"rotation":3,"point":{"row":1,"column":-2}}},{"author":"human","move":{"claim":1,"rotation":0,"point":{"row":0,"column":2}}}]},"game":"veredas"}
"""#

private let matchNumberedTwo = #"""
{"content":{"options":{"scoresMeadows":true,"halvesSmallForests":false,"opponent":{"computer":{"_0":"casual"}},"length":"short","hasRiver":true,"flags":7,"hasHummingbird":true,"scoresUnfinished":true,"hasExtraWoods":true,"players":2},"initial":{"current":47,"discarded":[],"table":{"options":{"scoresMeadows":true,"halvesSmallForests":false,"opponent":{"computer":{"_0":"casual"}},"length":"short","hasRiver":true,"flags":7,"hasHummingbird":true,"scoresUnfinished":true,"hasExtraWoods":true,"players":2},"events":[],"flags":[7,7],"land":{"tiles":[{"rotation":0,"point":{"column":0,"row":0},"kind":41}],"flags":[]},"perches":[-1,-1],"scores":[0,0],"tally":[0,0,0,0,0,0,0,0,0,0]},"bag":[3,43,33,40,12,31,29,34,15,16,4,12,5,40,14,4,6,50,42,15,45,37,49,13,5,21,44,7,8,46,22,20,6,17,9,10,11,52,19,25,5,29,1,35,8,23,18,48,26,24,4,18,11,0,13,51,28,36,2,1],"turn":1},"entries":[{"author":"human","move":{"point":{"column":0,"row":1},"rotation":2}},{"author":"human","move":{"point":{"column":0,"row":2},"claim":2,"rotation":2}},{"author":"human","move":{"point":{"column":0,"row":3},"claim":2,"rotation":0}},{"author":"human","move":{"point":{"column":0,"row":4},"claim":1,"rotation":2}},{"author":"human","move":{"point":{"column":1,"row":4},"claim":2,"rotation":1}},{"author":"human","move":{"point":{"column":2,"row":4},"claim":0,"rotation":0}},{"author":"human","move":{"point":{"column":2,"row":5},"claim":0,"rotation":2}},{"author":"human","move":{"rotation":0,"point":{"column":3,"row":5},"flight":"lands","claim":0}},{"author":"human","move":{"point":{"column":3,"row":6},"claim":0,"rotation":2}},{"author":"human","move":{"point":{"column":4,"row":6},"rotation":1}},{"author":"human","move":{"point":{"column":5,"row":6},"rotation":3}},{"author":"human","move":{"point":{"column":5,"row":7},"claim":1,"rotation":0}},{"author":"human","move":{"point":{"column":-1,"row":0},"claim":1,"rotation":1}},{"author":"human","move":{"point":{"column":-1,"row":2},"claim":2,"rotation":1}},{"author":"human","move":{"point":{"column":1,"row":0},"claim":3,"rotation":0}},{"author":"human","move":{"point":{"column":6,"row":6},"claim":3,"rotation":2}},{"author":"human","move":{"rotation":0,"point":{"column":4,"row":5},"flight":"lands","claim":0}},{"author":"human","move":{"point":{"column":3,"row":7},"flight":"returns","rotation":1}}],"cursor":18,"seed":16},"format":1,"rulesVersion":2,"game":"veredas"}
"""#

private let optionsNumberedTwo = #"""
{"rulesVersion":2,"options":{"players":2,"opponent":{"computer":{"_0":"casual"}},"length":"short","flags":7,"scoresMeadows":true,"halvesSmallForests":false,"scoresUnfinished":true,"hasRiver":true,"hasHummingbird":true,"hasExtraWoods":true}}
"""#
