import Foundation
import SuiteCore
@testable import SuiteUI
import SwiftUI
import Synchronization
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

    /// Uma sequência de jogadas do computador, sem meio segundo de sossego, também é gravada.
    @Test func fastMovesDoNotPostponeSaving() async throws {
        let first = session()
        first.newGame(options: 7)
        await wait { first.acceptsInput }
        // São 18 jogadas em quase dois segundos; a partida só acaba em 21.
        for _ in 0..<18 {
            first.play(1)
            try await Task.sleep(for: .milliseconds(100))
        }
        // Sem `close()`: é o que sobraria se o app caísse agora.
        let second = session()
        second.open()
        await wait { second.acceptsInput }
        #expect(try #require(second.state) > 5 && second.options == 7)
    }

    @Test func onlyMovesByThePlayerMakeAMatchWorthAsking() async {
        let session = session()
        #expect(session.stake == .none)
        session.newGame(options: 21)
        await wait { session.match != nil && !session.isPreparing }
        for _ in 0..<14 { session.play(1) }
        #expect(session.stake == .none)
        session.play(1)
        #expect(session.stake == .some)
        session.undo()
        #expect(session.stake == .none)
        for _ in 0..<7 { session.play(1) }
        #expect(session.status.isFinished && session.stake == .none)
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
        var length = 600
        var random: SeededGenerator
    }
    static let rulesVersion = 1
    static let defaultOptions = 600
    static let ticksPerSecond = 60
    static func newGame(options: Int, seed: UInt64) -> State {
        State(length: max(600, options), random: SeededGenerator(seed: seed))
    }
    static func apply(_ input: Int, to state: inout State) -> Bool {
        guard input > 0 else { return false }
        if input == endsNow { state.ticks = 600 } else { state.position += input }
        return true
    }
    static let endsNow = 1_000
    static func tick(_ state: inout State) {
        state.ticks += 1
        state.position += state.random.int(below: 5) - 2
    }
    static func status(of state: State) -> GameStatus { state.ticks >= state.length ? .finished(.lost) : .playing }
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

    /// O que decide se Recomeçar e Novo jogo perguntam antes de apagar.
    @Test func longMatchesAreWorthAsking() async throws {
        let session = RealtimeSession<Bounce>(game: "bola", store: store)
        #expect(session.stake == .none)
        session.newGame(options: .max, seed: 5)
        while session.isPreparing { try await Task.sleep(for: .milliseconds(5)) }
        session.speed = 100
        for _ in 0..<11 { session.advance(by: .milliseconds(100)) }
        #expect(session.stake == .none)
        for _ in 0..<2 { session.advance(by: .milliseconds(100)) }
        #expect(session.stake == .some)
        for _ in 0..<50 { session.advance(by: .milliseconds(100)) }
        #expect(session.stake == .high)

        // O tempo jogado vai no arquivo; em um arquivo antigo, sem ele, a partida conta como longa.
        session.restart()
        while session.isPreparing { try await Task.sleep(for: .milliseconds(5)) }
        #expect(session.stake == .none)
        session.save()
        let reopened = RealtimeSession<Bounce>(game: "bola", store: store)
        reopened.open()
        #expect(reopened.stake == .none)
        var file = try JSONSerialization.jsonObject(with: #require(store.read("bola"))) as! [String: Any]
        let key = try #require(file.first { ($0.value as? [String: Any])?["played"] != nil }?.key)
        var record = file[key] as! [String: Any]
        record["played"] = nil
        file[key] = record
        try store.write(JSONSerialization.data(withJSONObject: file), for: "bola")
        let old = RealtimeSession<Bounce>(game: "bola", store: store)
        old.open()
        #expect(old.stake == .high)
    }

    @Test func aGameEndedByThePlayerIsForgotten() async throws {
        let session = RealtimeSession<Bounce>(game: "bola", store: store)
        session.newGame(seed: 5)
        while session.isPreparing { try await Task.sleep(for: .milliseconds(5)) }
        session.save()
        #expect(store.read("bola") != nil)
        #expect(session.send(Bounce.endsNow) && session.status.isFinished)
        #expect(store.read("bola") == nil)
    }
}

@MainActor @Suite(.serialized) struct RealtimeScreenTests {
    let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))

    /// A tela em volta do tabuleiro lê só isto. Se um quadro comum a acordasse, o app gastaria muita CPU.
    @Test func framesDoNotWakeTheScreenAroundTheBoard() async throws {
        let session = RealtimeSession<Bounce>(game: "bola", store: store)
        session.newGame(options: 60, seed: 5)
        while session.isPreparing { try await Task.sleep(for: .milliseconds(5)) }
        let wakes = Counter()
        withObservationTracking {
            _ = (session.status, session.options, session.hasRun, session.isRunning, session.isPaused, session.failure)
        } onChange: { wakes.value += 1 }
        let before = session.run?.state
        for _ in 0..<5 { session.advance(by: .milliseconds(16)) }
        #expect(session.run?.state != before && wakes.value == 0)
        #expect(session.options == 60 && session.hasRun && session.isRunning)
        while session.isRunning { session.advance(by: .milliseconds(100)) }
        #expect(wakes.value == 1 && session.status == .finished(.lost))
    }

    @Test func pausesForMenusAndWhenTheAppIsInactive() async throws {
        let key = "RodarEmSegundoPlano"
        defer { UserDefaults.standard.removeObject(forKey: key) }

        // O processo dos testes nunca é o app ativo.
        let inactive = RealtimeSession<Bounce>(game: "inativo", store: store)
        let first = show(inactive)
        try await wait { inactive.hasRun && inactive.isPaused }
        #expect(!inactive.isRunning)
        first.close()

        UserDefaults.standard.set(true, forKey: key)
        let session = RealtimeSession<Bounce>(game: "menu", store: store)
        let second = show(session)
        try await wait { session.isRunning }
        try await Task.sleep(for: .milliseconds(50))
        #expect(session.isRunning)
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: NSMenu())
        try await wait { session.isPaused }
        #expect(session.isPaused)
        second.close()
    }

    private func show(_ session: RealtimeSession<Bounce>) -> NSWindow {
        let info = GameInfo(id: "bola", title: "Bola", tagline: "", family: .action, rules: [], controls: [])
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: RealtimeScaffold(
            info, session: session, caption: { "\($0.ticks)" }, result: { _, _ in GameResult("Fim", "") },
            board: { state, _ in Text("\(state.position)") }, optionsForm: { _ in EmptyView() }))
        window.contentView?.layoutSubtreeIfNeeded()
        return window
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<400 where !condition() { try await Task.sleep(for: .milliseconds(5)) }
    }

    private final class Counter: @unchecked Sendable { var value = 0 }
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

@Suite struct QuantityTests {
    @Test func namesAndSignsAgreeWithTheNumber() {
        #expect(quantity(0, "ponto", "pontos") == "0 pontos" && quantity(1, "ponto", "pontos") == "1 ponto")
        #expect(quantity(-1, "ponto", "pontos") == "−1 ponto" && tally(-60) == "−60" && tally(.min).hasPrefix("−9"))
        #expect(tally(1_234_567) == "1.234.567" && quantity(-1000, "ponto", "pontos") == "−1.000 pontos")
    }

    /// Os textos são em português em qualquer sistema: um número escrito sem dizer o idioma sai "1,000" num sistema em inglês.
    @Test func numbersAlwaysFollowPortuguese() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var count = 0
        for folder in ["Sources", "Games", "Kits"] {
            for case let file as URL in FileManager.default.enumerator(at: root.appending(path: folder), includingPropertiesForKeys: nil) ?? .init()
            where file.pathExtension == "swift" && !file.pathComponents.contains("Tests") {
                count += 1
                let bad = Self.unlocalized(in: try String(contentsOf: file, encoding: .utf8))
                #expect(bad.isEmpty, "\(file.lastPathComponent)\n\(bad.joined(separator: "\n"))")
            }
        }
        #expect(count > 100)
        #expect(Self.unlocalized(in: "a.formatted()\nb.formatted(.number.precision(.fractionLength(1)))\nc.formatted(.list(type: .and))").count == 3)
        #expect(Self.unlocalized(in: #"a.formatted(.number.locale(.init(identifier: "pt_BR")))"#).isEmpty)
    }

    private static func unlocalized(in code: String) -> [String] {
        code.split(separator: "\n").map(String.init).filter { line in
            line.matches(of: /\.formatted\((?:\)|\.)/).contains { !line[$0.range.upperBound...].prefix(60).contains("pt_BR") }
        }
    }
}

@MainActor @Suite struct HintTests {
    private struct Step: PuzzleHint {
        let move: Int
        let explanation = "Some 1."
    }

    /// Conta as buscas largadas no meio.
    private final class Abandoned: Sendable {
        let count = Mutex(0)
    }

    @Test func abandonedSearchesStop() async throws {
        let session = GameSession<Count>(
            game: "conta", store: SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)))
        session.open()
        for _ in 0..<1000 where !session.acceptsInput { try await Task.sleep(for: .milliseconds(5)) }
        let abandoned = Abandoned()
        let assistant = HintAssistant<Count, Step>(session: session) { state in
            let end = ContinuousClock.now + .seconds(state == 0 ? 20 : 0)
            while ContinuousClock.now < end {
                if Task.isCancelled {
                    abandoned.count.withLock { $0 += 1 }
                    return nil
                }
                usleep(500)
            }
            return Step(move: 1)
        }
        assistant.request()
        try await Task.sleep(for: .milliseconds(50))
        assistant.clear()
        for _ in 0..<400 where abandoned.count.withLock({ $0 }) == 0 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(abandoned.count.withLock { $0 } == 1 && assistant.hint == nil)

        // A busca largada não impede a próxima.
        #expect(session.play(1))
        assistant.request()
        for _ in 0..<400 where assistant.hint == nil { try await Task.sleep(for: .milliseconds(5)) }
        #expect(assistant.hint?.move == 1)
    }
}
