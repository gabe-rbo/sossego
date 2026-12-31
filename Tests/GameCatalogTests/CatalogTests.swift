import AppKit
import Foundation
import GameCatalog
import SuiteUI
import SwiftUI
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

    /// Um tutorial é curto, cada página cabe no lugar dela e o desenho tem o tamanho da cena.
    @Test func tutorialsFitTheirPages() {
        for game in GameCatalog.games {
            let pages = game.makeTutorial()
            guard !pages.isEmpty else { continue }
            #expect((4...10).contains(pages.count), "\(game.id): \(pages.count) páginas")
            #expect(Set(pages.map(\.title)).count == pages.count, "\(game.id)")
            for page in pages {
                #expect(!page.title.isEmpty && !page.text.contains("**"), "\(game.id): \(page.title)")
                func box(_ text: String, _ font: NSFont) -> CGRect {
                    NSAttributedString(string: text, attributes: [.font: font])
                        .boundingRect(with: NSSize(width: TutorialView.textSize.width - 10, height: 999), options: .usesLineFragmentOrigin)
                }
                let title = box(page.title, .systemFont(ofSize: 19, weight: .semibold))
                #expect(title.height < 30, "\(game.id): o título “\(page.title)” passa de uma linha")
                let text = box(page.text, .systemFont(ofSize: 14))
                #expect(text.height <= 54, "\(game.id): o texto de “\(page.title)” passa de três linhas")
                #expect(NSHostingView(rootView: page.drawing()).fittingSize == CGSize(width: 480, height: 230), "\(game.id): \(page.title)")
            }
        }
    }
}
