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

/// Só anda quando o teste manda. Soma o que recebe, e perde se passar de 9.
private enum Tally: RealtimeRules {
    static let rulesVersion = 1
    static let defaultOptions = 0
    static let acceptsInputWhilePaused = true
    static func newGame(options: Int, seed: UInt64) throws -> Int { 0 }
    static func apply(_ input: Int, to state: inout Int) -> Bool { state += input; return true }
    static func tick(_ state: inout Int) {}
    static func status(of state: Int) -> GameStatus { state > 9 ? .finished(.lost) : .playing }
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

private struct LiveScreen: View {
    let session: RealtimeSession<Tally>
    let spy: Spy
    var body: some View {
        Color.clear.frame(width: 50, height: 50)
            .sounds(spy, in: session, watch: { $0 }) { old, new in new > old ? .capture : nil }
            .defaultAppStorage(UserDefaults(suiteName: "sossego-teste-som-vivo")!)
    }
}

@MainActor private func show(_ view: some View) -> (window: NSWindow, settle: () async -> Void) {
    let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 50, height: 50), styleMask: .borderless,
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: view)
    window.orderBack(nil)
    return (window, {
        for _ in 0..<10 {
            window.contentView?.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .milliseconds(10))
        }
    })
}

@MainActor @Suite struct SoundTests {
    @Test func onlyNewMovesAreHeard() async throws {
        UserDefaults().removePersistentDomain(forName: "sossego-teste-som")
        let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        let session = GameSession<Climb>(game: "subida", store: store)
        let spy = Spy(), tune = TuneSpy()
        let (window, settle) = show(Screen(session: session, spy: spy, tune: tune))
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

    @Test func realtimeNumbersAreHeard() async throws {
        let defaults = UserDefaults(suiteName: "sossego-teste-som-vivo")!
        UserDefaults().removePersistentDomain(forName: "sossego-teste-som-vivo")
        let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        let session = RealtimeSession<Tally>(game: "soma", store: store)
        let spy = Spy()
        let (window, settle) = show(LiveScreen(session: session, spy: spy))
        session.newGame(seed: 1)
        await settle()
        #expect(spy.isEnabled && spy.heard.isEmpty)
        session.send(2)
        await settle()
        #expect(spy.heard == [.capture])
        // Recomeçar diminui a conta, e uma partida nova troca a semente: silêncio.
        session.restart()
        await settle()
        session.newGame(seed: 2)
        await settle()
        #expect(spy.heard == [.capture])
        // Desligados, nem o fim toca. Religar no meio não toca o que passou.
        defaults.set(false, forKey: SoundSettings.effects)
        await settle()
        session.send(3)
        await settle()
        defaults.set(true, forKey: SoundSettings.effects)
        await settle()
        #expect(spy.heard == [.capture])
        session.send(20)
        await settle()
        #expect(spy.heard.last == .loss)
        window.contentView = nil
        window.close()
    }
}
