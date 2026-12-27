import Foundation
import GameCatalog
import SuiteUI
import Testing

@MainActor @Suite struct CatalogTests {
    /// Falha se um jogo em `Games/` ficou de fora da compilação.
    @Test func everyFolderIsInTheCatalog() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Games")
        let folders = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { !$0.hasPrefix(".") }.sorted()
        let filter = ProcessInfo.processInfo.environment["GAMES"].map { Set($0.split(separator: ",").map(String.init)) }
        #expect(GameCatalog.folders == folders.filter { filter?.contains($0) ?? true })
    }

    @Test func identifiersAreUniqueAndSafeAsFileNames() {
        let ids = GameCatalog.games.map(\.id)
        #expect(Set(ids).count == ids.count)
        for id in ids { #expect(id.wholeMatch(of: /[a-z0-9-]+/) != nil, "\(id)") }
    }

    @Test func everyGameExplainsItself() {
        for game in GameCatalog.games {
            #expect(!game.info.title.isEmpty && !game.info.tagline.isEmpty, "\(game.id)")
            #expect(!game.info.rules.isEmpty && !game.info.controls.isEmpty, "\(game.id)")
        }
    }
}
