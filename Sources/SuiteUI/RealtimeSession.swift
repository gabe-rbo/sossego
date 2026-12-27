import Foundation
import Observation
import SuiteCore

/// Conduz uma partida em tempo real: cria, avança, pausa e salva.
@MainActor @Observable
public final class RealtimeSession<R: RealtimeRules> {
    public private(set) var run: RealtimeRun<R>?
    public private(set) var isPreparing = false
    public private(set) var isPaused = false
    public private(set) var failure: String?
    /// Multiplicador do tempo do jogo.
    public var speed = 1

    @ObservationIgnored private let game: String
    @ObservationIgnored private let store: SaveStore
    @ObservationIgnored private var epoch = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var sinceSave: Duration = .zero

    /// Um quadro nunca vale mais que isto. Depois de um engasgo, o jogo atrasa em vez de saltar.
    private static var longestFrame: Duration { .milliseconds(100) }

    public init(game: String, store: SaveStore) {
        self.game = game
        self.store = store
    }

    public var options: R.Options {
        run?.options ?? store.savedOptions(for: game, rulesVersion: R.rulesVersion) ?? R.defaultOptions
    }
    public var status: GameStatus { run?.status ?? .playing }
    /// O relógio do jogo está andando.
    public var isRunning: Bool { run != nil && !isPreparing && !isPaused && !status.isFinished }

    // MARK: Comandos

    /// Abre a partida salva, pausada, ou começa outra.
    public func open() {
        guard run == nil else { return }
        if let data = store.read(game), let saved = try? RealtimeRun<R>(decoding: data, game: game) {
            run = saved
            isPaused = true
        } else {
            newGame()
        }
    }

    public func close() {
        epoch += 1
        work?.cancel()
        isPreparing = false
        pause()
    }

    public func newGame(options: R.Options? = nil, seed: UInt64 = .random(in: .min ... .max)) {
        let options = options ?? self.options
        store.saveOptions(options, for: game, rulesVersion: R.rulesVersion)
        epoch += 1
        work?.cancel()
        failure = nil
        isPreparing = true
        let ticket = epoch
        let job = Task.detached(priority: .userInitiated) { try RealtimeRun<R>(options: options, seed: seed) }
        work = Task { [weak self] in
            let result = await withTaskCancellationHandler { await job.result } onCancel: { job.cancel() }
            guard let self, self.epoch == ticket else { return }
            self.isPreparing = false
            switch result {
            case .success(let run):
                self.run = run
                self.isPaused = false
            case .failure: self.failure = "Não foi possível criar este jogo. Tente outras opções."
            }
        }
    }

    public func restart() {
        guard let run else { return }
        newGame(options: run.options, seed: run.seed)
    }

    public func pause() {
        if !status.isFinished { isPaused = true }
        save()
    }

    public func resume() { isPaused = false }

    /// Age agora, entre dois passos. Devolve `false` se a ação não vale.
    @discardableResult
    public func send(_ input: R.Input) -> Bool {
        guard !isPreparing, isRunning || (isPaused && R.acceptsInputWhilePaused) else { return false }
        return run?.apply(input) ?? false
    }

    /// Chamado a cada quadro da tela.
    public func advance(by time: Duration) {
        guard isRunning, var next = run else { return }
        next.advance(by: min(time, Self.longestFrame) * speed)
        run = next
        sinceSave += time
        if next.status.isFinished || sinceSave > .seconds(10) { save() }
    }

    /// Uma partida terminada não fica salva.
    public func save() {
        sinceSave = .zero
        guard let run else { return }
        if run.status.isFinished {
            store.remove(game)
        } else if let data = try? run.encoded(game: game) {
            try? store.write(data, for: game)
        }
    }
}
