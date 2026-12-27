import Foundation
import Observation
import SuiteCore

/// Conduz uma partida em tempo real: cria, avança, pausa e salva.
///
/// `run` muda a cada quadro, e quem o lê no `body` é refeito a cada quadro. Fora do tabuleiro, leia só as
/// outras propriedades (`status`, `options`, `hasRun`, `isRunning`), que mudam poucas vezes por partida.
@MainActor @Observable
public final class RealtimeSession<R: RealtimeRules> {
    public private(set) var run: RealtimeRun<R>? {
        didSet {
            // Guardadas à parte, e só quando mudam, para não acordar a tela inteira.
            let status = run?.status ?? .playing
            if self.status != status { self.status = status }
            if hasRun != (run != nil) { hasRun = run != nil }
        }
    }
    public private(set) var status: GameStatus = .playing
    public private(set) var hasRun = false
    public private(set) var isPreparing = false
    public private(set) var isPaused = false
    public private(set) var failure: String?
    /// Multiplicador do tempo do jogo.
    public var speed = 1

    /// As opções da partida aberta, ou as últimas escolhidas.
    public private(set) var options: R.Options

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
        options = store.savedOptions(for: game, rulesVersion: R.rulesVersion) ?? R.defaultOptions
    }

    /// O relógio do jogo está andando.
    public var isRunning: Bool { hasRun && !isPreparing && !isPaused && !status.isFinished }

    // MARK: Comandos

    /// Abre a partida salva, pausada, ou começa outra.
    public func open() {
        guard run == nil else { return }
        if let data = store.read(game), let saved = try? RealtimeRun<R>(decoding: data, game: game) {
            options = saved.options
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
        // Se não der para criar a partida, continuam valendo as opções da que está aberta.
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
                self.options = run.options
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
        guard run?.apply(input) == true else { return false }
        // A partida pode acabar aqui, com o relógio já parado: sem isto, o arquivo antigo dela voltaria.
        if status.isFinished { save() }
        return true
    }

    /// Chamado a cada quadro da tela.
    public func advance(by time: Duration) {
        guard isRunning else { return }
        run?.advance(by: min(time, Self.longestFrame) * speed)
        sinceSave += time
        if status.isFinished || sinceSave > .seconds(10) { save() }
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
