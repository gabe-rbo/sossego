import Foundation
import SuiteCore
@testable import SuiteUI
import SwiftUI
import Testing

/// Some 1 a 3 até chegar a 21. Joga um lugar por vez.
private enum Count: MultiplayerRules {
    static let rulesVersion = 1
    static let defaultOptions = 21
    static func newGame(options: Int, seed: UInt64) throws -> Int {
        guard options > 0 else { throw CocoaError(.featureUnsupported) }
        // Simula um gerador demorado que respeita o cancelamento.
        if options >= 1000 {
            for _ in 0..<2000 {
                try Task.checkCancellation()
                usleep(1000)
            }
        }
        return 0
    }
    static func applying(_ move: Int, to state: Int) -> Int? { (1...3).contains(move) ? state + move : nil }
    static func status(of state: Int) -> GameStatus { state >= 21 ? .finished(.draw) : .playing }
    static func seatToMove(in state: Int) -> Seat? { state >= 21 ? nil : Seat(state % 2) }
    static func observation(of state: Int, for seat: Seat) -> Int { state }
}

private struct SlowPlayer: ComputerPlayer {
    typealias Rules = Count
    let delay: Duration
    func chooseMove(from observation: Int, seat: Seat, random: inout SeededGenerator) throws -> Int {
        let end = ContinuousClock.now + delay
        while ContinuousClock.now < end {
            try Task.checkCancellation()
            usleep(500)
        }
        return 1
    }
}

@MainActor @Suite struct SessionTests {
    let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))

    private func session(_ player: SlowPlayer? = nil) -> GameSession<Count> {
        GameSession(game: "conta", store: store, computer: player.map { player in
            .players(pause: .zero) { _, _ in [Seat(1): player] }
        })
    }

    private func wait(_ condition: () -> Bool) async {
        for _ in 0..<1000 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(condition())
    }

    @Test func computerRepliesAndUndoReturnsToTheHuman() async {
        let session = session(SlowPlayer(delay: .milliseconds(5)))
        session.open()
        await wait { session.acceptsInput }
        #expect(session.play(1))
        #expect(session.isThinking && !session.acceptsInput)
        await wait { session.acceptsInput }
        #expect(session.state == 2)
        session.undo()
        #expect(session.state == 0 && session.acceptsInput)
    }

    @Test func lateReplyNeverLandsAfterUndo() async {
        let session = session(SlowPlayer(delay: .milliseconds(80)))
        session.open()
        await wait { session.acceptsInput }
        session.play(1)
        try? await Task.sleep(for: .milliseconds(20))
        session.undo()
        #expect(session.state == 0 && !session.isThinking)
        try? await Task.sleep(for: .milliseconds(150))
        #expect(session.state == 0)
    }

    @Test func closingStopsTheComputerAndReopeningResumesIt() async {
        let first = session(SlowPlayer(delay: .milliseconds(80)))
        first.open()
        await wait { first.acceptsInput }
        first.play(1)
        first.close()
        try? await Task.sleep(for: .milliseconds(150))
        #expect(first.state == 1 && !first.isThinking)

        let second = session(SlowPlayer(delay: .milliseconds(5)))
        second.open()
        await wait { second.state == 2 }
    }

    @Test func aNewerGameReplacesOneStillBeingGenerated() async {
        let session = session()
        session.newGame(options: 5000)
        session.newGame(options: 21)
        await wait { !session.isPreparing }
        #expect(session.options == 21)
    }

    @Test func savesResumeAndFinishedGamesAreForgotten() async {
        let first = session()
        first.newGame(options: 7, seed: 9)
        await wait { first.acceptsInput }
        for _ in 0..<3 { first.play(3) }
        first.close()

        let second = session()
        second.open()
        await wait { second.acceptsInput }
        #expect(second.state == 9 && second.options == 7 && second.match?.seed == 9 && second.canUndo)
        for _ in 0..<4 { second.play(3) }
        #expect(second.status.isFinished)
        second.close()
        #expect(store.read("conta") == nil)

        let third = session()
        third.open()
        await wait { third.acceptsInput }
        #expect(third.state == 0 && third.options == 7)
    }

    @Test func damagedSaveStartsANewGame() async throws {
        try store.write(Data("lixo".utf8), for: "conta")
        let session = session()
        session.open()
        await wait { session.acceptsInput }
        #expect(session.state == 0 && session.failure == nil)
    }

    @Test func impossibleOptionsAreReported() async {
        let session = session()
        session.newGame(options: 0)
        await wait { session.failure != nil }
        #expect(!session.isPreparing && session.match == nil)
    }

    @Test func automaticMovesUndoTogether() async {
        let session = session()
        session.open()
        await wait { session.acceptsInput }
        session.play(1)
        session.playAutomatically([1, 1, 1], every: .milliseconds(1))
        await wait { session.state == 4 }
        session.undo()
        #expect(session.state == 0)
    }
}

@Suite struct GridMetricsTests {
    @Test func everyCellMapsBackToItself() {
        let metrics = GridMetrics(
            size: GridSize(rows: 9, columns: 13), fitting: CGSize(width: 700, height: 500), maximumCell: 64)
        #expect(metrics.cell == 53)
        for p in metrics.size.points { #expect(metrics.point(at: metrics.center(p)) == p) }
        #expect(metrics.point(at: CGPoint(x: -1, y: 5)) == nil)
        #expect(metrics.point(at: CGPoint(x: 13 * 53 + 1, y: 5)) == nil)
    }
}

/// Uma bola que anda e quica; bater na raquete conta ponto. Usa sorteio a cada passo.
private enum Bounce: RealtimeRules {
    struct State: Codable, Equatable, Sendable {
        var ticks = 0
        var position = 0
        var random: SeededGenerator
    }
    static let rulesVersion = 1
    static let defaultOptions = 600
    static let ticksPerSecond = 60
    static func newGame(options: Int, seed: UInt64) -> State { State(random: SeededGenerator(seed: seed)) }
    static func apply(_ input: Int, to state: inout State) -> Bool {
        guard input > 0 else { return false }
        state.position += input
        return true
    }
    static func tick(_ state: inout State) {
        state.ticks += 1
        state.position += state.random.int(below: 5) - 2
    }
    static func status(of state: State) -> GameStatus { state.ticks >= 600 ? .finished(.lost) : .playing }
}

@MainActor @Suite struct RealtimeTests {
    let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))

    @Test func resultDoesNotDependOnFrameRate() throws {
        var smooth = try RealtimeRun<Bounce>(options: 600, seed: 3)
        var choppy = smooth
        for _ in 0..<240 { smooth.advance(by: .seconds(1) / 120) }
        for _ in 0..<40 { choppy.advance(by: .milliseconds(50)) }
        #expect(smooth.state == choppy.state && abs(smooth.state.ticks - 120) <= 1)
        #expect((0..<1).contains(smooth.progress))
    }

    @Test func stopsExactlyAtTheEnd() throws {
        var run = try RealtimeRun<Bounce>(options: 600, seed: 3)
        run.advance(by: .seconds(60))
        #expect(run.state.ticks == 600 && run.progress == 0)
        let accepted = run.apply(1)
        #expect(!accepted)
    }

    @Test func pausesSavesAndReopensPaused() async throws {
        let first = RealtimeSession<Bounce>(game: "bola", store: store)
        first.newGame(seed: 5)
        while first.isPreparing { try await Task.sleep(for: .milliseconds(5)) }
        for _ in 0..<30 { first.advance(by: .milliseconds(50)) }
        #expect(first.send(2) && !first.send(0))
        first.pause()
        let state = first.run?.state
        first.advance(by: .milliseconds(50))
        #expect(first.run?.state == state && !first.send(1))

        let second = RealtimeSession<Bounce>(game: "bola", store: store)
        second.open()
        #expect(second.run?.state == state && second.isPaused)
        second.resume()
        // Um engasgo de cinco segundos vale no máximo um décimo de segundo de jogo.
        second.advance(by: .seconds(5))
        #expect(second.run!.state.ticks - state!.ticks <= 6)
        while !second.status.isFinished { second.advance(by: .milliseconds(100)) }
        #expect(store.read("bola") == nil)
    }
}

@MainActor @Suite struct PresetTests {
    private struct Rules: Hashable { var isClosed: Bool; var target: Int; var level = 1 }

    @Test func recognisesVariantsAndIgnoresWhatIsNotARule() {
        let presets = [("Aberto", Rules(isClosed: false, target: 3000)), ("Fechado", Rules(isClosed: true, target: 3000))]
        func current(_ rules: Rules) -> Int? {
            PresetPicker(selection: .constant(rules), presets: presets) { now, preset in
                var next = preset
                next.level = now.level
                return next
            }.current
        }
        #expect(current(Rules(isClosed: true, target: 3000, level: 4)) == 1)
        #expect(current(Rules(isClosed: true, target: 2000)) == nil)
    }
}
