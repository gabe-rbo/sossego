import Foundation
import SuiteCore
@testable import SuiteUI
import SwiftUI
import Testing

@MainActor @Suite struct TutorialTests {
    @Test func opensAloneOnlyOncePerGame() throws {
        let name = "teste-tutorial-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(TutorialMemory.opensAlone("a", in: defaults))
        TutorialMemory.markSeen("a", in: defaults)
        #expect(!TutorialMemory.opensAlone("a", in: defaults))
        #expect(TutorialMemory.opensAlone("b", in: defaults))
    }

    private enum Plain: GameModule {
        static let info = GameInfo(id: "a", title: "A", tagline: "a", family: .logic, rules: ["a"], controls: ["a"])
        static func makeScreen(store: SaveStore) -> some View { EmptyView() }
        static func makeArtwork() -> some View { EmptyView() }
    }

    private enum Taught: GameModule {
        static let info = Plain.info
        static func makeScreen(store: SaveStore) -> some View { EmptyView() }
        static func makeArtwork() -> some View { EmptyView() }
        static func makeTutorial() -> [TutorialPage] { [TutorialPage("Um", "Dois.") { TutorialScene { EmptyView() } }] }
    }

    /// As páginas do jogo chegam ao catálogo; quem não tem tutorial continua sem.
    @Test func pagesReachTheCatalog() {
        #expect(AnyGameModule(Plain.self).makeTutorial().isEmpty)
        #expect(AnyGameModule(Taught.self).makeTutorial().map(\.title) == ["Um"])
    }
}
