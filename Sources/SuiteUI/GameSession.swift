import Foundation
import Observation
import SuiteCore

/// Como o computador decide. Use `players` para jogos com adversários.
public struct ComputerTurn<R: GameRules>: Sendable {
    /// Se é a vez do computador nesta posição.
    let isDue: @Sendable (R.State, R.Options) -> Bool
    let decide: @Sendable (R.State, R.Options, inout SeededGenerator) throws -> R.Move
    /// Tempo mínimo entre a jogada anterior e a resposta, para dar para acompanhar.
    let pause: Duration
}

extension ComputerTurn where R: MultiplayerRules {
    /// `seats` diz quais lugares são do computador. Cada jogador recebe só a observação do seu
    /// lugar, nunca a posição completa.
    public static func players(
        pause: Duration = .milliseconds(350),
        _ seats: @escaping @Sendable (R.State, R.Options) -> [Seat: any ComputerPlayer<R>]
    ) -> ComputerTurn {
        ComputerTurn(
            isDue: { state, options in
                R.seatToMove(in: state).map { seats(state, options)[$0] != nil } ?? false
            },
            decide: { state, options, random in
                guard let seat = R.seatToMove(in: state), let player = seats(state, options)[seat] else {
                    throw CancellationError()
                }
                return try player.chooseMove(
                    from: R.observation(of: state, for: seat), seat: seat, random: &random)
            },
            pause: pause)
    }
}

/// Conduz uma partida na interface: cria, joga, desfaz, salva e chama o computador.
///
/// Geração e busca rodam fora da thread principal. Toda mudança incrementa `epoch`, e um resultado
/// calculado para outra época é descartado: nada chega atrasado depois de desfazer ou sair da tela.
@MainActor @Observable
public final class GameSession<R: GameRules> {
    public private(set) var match: Match<R>?
    /// Criando um tabuleiro ou abrindo a partida salva.
    public private(set) var isPreparing = false
    public private(set) var isThinking = false
    public private(set) var failure: String?

    @ObservationIgnored private let game: String
    @ObservationIgnored private let store: SaveStore
    @ObservationIgnored private let computer: ComputerTurn<R>?
    @ObservationIgnored private var epoch = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var needsSave = false
    @ObservationIgnored private var isOpen = false

    public init(game: String, store: SaveStore, computer: ComputerTurn<R>? = nil) {
        self.game = game
        self.store = store
        self.computer = computer
    }

    // MARK: Consulta

    public var state: R.State? { match?.state }
    public var options: R.Options { match?.options ?? savedOptions ?? R.defaultOptions }
    public var status: GameStatus { match?.status ?? .playing }
    /// O jogador pode agir agora.
    public var acceptsInput: Bool { match != nil && !isPreparing && !isThinking && !status.isFinished }
    public var canUndo: Bool { !isPreparing && match?.canUndo == true }
    public var canRestart: Bool { !isPreparing && match?.canRestart == true }
    public var canRedo: Bool { !isPreparing && match?.canRedo == true }

    // MARK: Comandos

    /// Continua a partida salva ou começa outra. A `GameScaffold` chama isto ao aparecer.
    public func open() {
        isOpen = true
        guard match == nil else { return resumeComputer() }
        if let data = store.read(game) {
            prepare { [game, options] in
                if let saved = try? Match<R>(decoding: data, game: game) { return saved }
                return try Match(options: options, seed: .random(in: .min ... .max))
            }
        } else {
            newGame()
        }
    }

    /// Para todo o trabalho em segundo plano e grava. A `GameScaffold` chama isto ao sair.
    public func close() {
        isOpen = false
        stopWork()
        isPreparing = false
        flush()
    }

    public func newGame(options: R.Options? = nil, seed: UInt64 = .random(in: .min ... .max)) {
        let options = options ?? self.options
        savedOptions = options
        prepare { try Match(options: options, seed: seed) }
    }

    /// Recomeça o mesmo tabuleiro.
    public func restart() {
        guard canRestart, let match else { return }
        change(to: match.restarted())
    }

    /// Joga pelo usuário. Devolve `false`, sem mudar nada, se a jogada for ilegal agora.
    @discardableResult
    public func play(_ move: R.Move) -> Bool {
        guard acceptsInput, var next = match, next.play(move) else { return false }
        change(to: next)
        return true
    }

    /// Joga uma sequência que é consequência da última jogada, como completar a paciência.
    /// Qualquer ação do usuário interrompe a sequência; Desfazer volta tudo de uma vez.
    public func playAutomatically(_ moves: [R.Move], every interval: Duration = .milliseconds(80)) {
        guard acceptsInput, !moves.isEmpty else { return }
        stopWork()
        work = Task { [weak self] in
            for move in moves {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self, var next = self.match,
                      next.play(move, by: .automatic) else { return }
                self.match = next
                self.scheduleSave()
            }
            self?.resumeComputer()
        }
    }

    public func undo() {
        guard canUndo, var next = match, next.undo() else { return }
        change(to: next)
    }

    public func redo() {
        guard canRedo, var next = match, next.redo() else { return }
        change(to: next)
    }

    // MARK: Trabalho em segundo plano

    private func stopWork() {
        epoch += 1
        work?.cancel()
        work = nil
        isThinking = false
    }

    private func change(to next: Match<R>) {
        stopWork()
        match = next
        scheduleSave()
        resumeComputer()
    }

    private func prepare(_ make: @escaping @Sendable () throws -> Match<R>) {
        stopWork()
        failure = nil
        isPreparing = true
        let ticket = epoch
        let job = Task.detached(priority: .userInitiated) { try make() }
        work = Task { [weak self] in
            let result = await withTaskCancellationHandler { await job.result } onCancel: { job.cancel() }
            guard let self, self.epoch == ticket else { return }
            self.isPreparing = false
            switch result {
            case .success(let match): self.change(to: match)
            case .failure: self.failure = "Não foi possível criar este jogo. Tente outras opções."
            }
        }
    }

    private func resumeComputer() {
        guard isOpen, !isThinking, !isPreparing, let computer, let match,
              !match.status.isFinished, computer.isDue(match.state, match.options)
        else { return }
        stopWork()
        isThinking = true
        let ticket = epoch
        let (state, options) = (match.state, match.options)
        // Mesma partida, mesma posição, mesmo sorteio.
        let seed = match.seed ^ (UInt64(match.cursor) &* 0x9E37_79B9_7F4A_7C15)
        let job = Task.detached(priority: .userInitiated) {
            var random = SeededGenerator(seed: seed)
            return try computer.decide(state, options, &random)
        }
        work = Task { [weak self] in
            async let pause: Void? = try? Task.sleep(for: computer.pause)
            let result = await withTaskCancellationHandler { await job.result } onCancel: { job.cancel() }
            _ = await pause
            guard let self, self.epoch == ticket else { return }
            self.isThinking = false
            guard case .success(let move) = result, var next = self.match, next.play(move, by: .computer) else {
                assertionFailure("O computador falhou ou escolheu uma jogada ilegal.")
                self.failure = "O computador não conseguiu jogar. Desfaça a última jogada ou comece outra partida."
                return
            }
            self.change(to: next)
        }
    }

    // MARK: Salvar

    private var savedOptions: R.Options? {
        get { store.savedOptions(for: game, rulesVersion: R.rulesVersion) }
        set { store.saveOptions(newValue, for: game, rulesVersion: R.rulesVersion) }
    }

    private func scheduleSave() {
        needsSave = true
        saving?.cancel()
        saving = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { self?.flush() }
        }
    }

    /// Grava já. Uma partida terminada não fica salva.
    public func flush() {
        saving?.cancel()
        guard needsSave, let match else { return }
        needsSave = false
        if match.status.isFinished {
            store.remove(game)
        } else if let data = try? match.encoded(game: game) {
            try? store.write(data, for: game)
        }
    }
}
