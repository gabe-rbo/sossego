import AppKit
import Foundation
import SuiteCore
@testable import SuiteUI
import SwiftUI
import Testing

private enum Climb: GameRules {
    static let rulesVersion = 1
    static let defaultOptions = 3
    static func newGame(options: Int, seed: UInt64) throws -> Int { 0 }
    static func applying(_ move: Int, to state: Int) -> Int? { state + move }
    static func status(of state: Int) -> GameStatus { state >= 3 ? .finished(.solved) : .playing }
}

@MainActor private final class Spy: CuePlayer {
    var isEnabled = false
    var heard: [Cue] = []
    var rests = 0
    func play(_ cue: Cue) { heard.append(cue) }
    func rest() { rests += 1 }
}

@MainActor private final class TuneSpy: TunePlayer {
    var isPlaying = false
    func rest() { isPlaying = false }
}

private struct Screen: View {
    let session: GameSession<Climb>
    let spy: Spy
    let tune: TuneSpy
    var body: some View {
        Color.clear.frame(width: 50, height: 50)
            .sounds(spy, music: tune, in: session) { old, new in new - old == 2 ? .slide : .place }
            .defaultAppStorage(UserDefaults(suiteName: "sossego-teste-som")!)
    }
}

@MainActor @Suite struct SoundTests {
    @Test func onlyNewMovesAreHeard() async throws {
        UserDefaults().removePersistentDomain(forName: "sossego-teste-som")
        let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        let session = GameSession<Climb>(game: "subida", store: store)
        let spy = Spy(), tune = TuneSpy()
        let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 50, height: 50), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Screen(session: session, spy: spy, tune: tune))
        window.orderBack(nil)
        func settle() async {
            for _ in 0..<10 {
                window.contentView?.layoutSubtreeIfNeeded()
                try? await Task.sleep(for: .milliseconds(10))
            }
        }
        session.newGame(seed: 1)
        await settle()
        // Os efeitos começam ligados e a música não; começar é silencioso.
        #expect(spy.isEnabled && spy.heard.isEmpty && !tune.isPlaying)
        session.play(1)
        await settle()
        #expect(spy.heard == [.place])
        session.undo()
        await settle()
        #expect(spy.heard == [.place])
        // Outra jogada depois de desfazer volta a soar, e a que termina a partida soa como vitória.
        session.play(2)
        await settle()
        session.play(1)
        await settle()
        #expect(spy.heard == [.place, .slide, .win])
        session.undo()
        session.newGame(seed: 2)
        await settle()
        #expect(spy.heard.count == 3)
        // Desligados, nada toca.
        UserDefaults(suiteName: "sossego-teste-som")!.set(false, forKey: SoundSettings.effects)
        await settle()
        session.play(1)
        await settle()
        #expect(!spy.isEnabled && spy.heard.count == 3)
        window.contentView = nil
        window.close()
    }
}
