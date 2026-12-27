import Foundation
import Observation
import SuiteCore

/// Como o computador decide. Use `players` para jogos com adversários.
public struct ComputerTurn<R: GameRules>: Sendable {
    typealias Decision = @Sendable (inout SeededGenerator) throws -> R.Move
    /// A decisão a calcular nesta posição, ou `nil` se não é a vez do computador. Quem joga se resolve na thread
    /// principal, onde estão a sala e a tela; só a conta roda fora dela.
    let decision: @MainActor @Sendable (R.State, R.Options) -> Decision?
    /// Tempo mínimo entre a jogada anterior e a resposta, para dar para acompanhar.
    let pause: Duration
}

extension ComputerTurn where R: MultiplayerRules {
    /// `seats` diz quais lugares são do computador. Cada jogador recebe só a observação do seu
    /// lugar, nunca a posição completa.
    public static func players(
        pause: Duration = .milliseconds(350),
        _ seats: @escaping @MainActor @Sendable (R.State, R.Options) -> [Seat: any ComputerPlayer<R>]
    ) -> ComputerTurn {
        ComputerTurn(
            decision: { state, options in
                guard let seat = R.seatToMove(in: state), let player = seats(state, options)[seat] else { return nil }
                return { random in
                    try player.chooseMove(from: R.observation(of: state, for: seat), seat: seat, random: &random)
                }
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
    public internal(set) var match: Match<R>?
    /// Criando um tabuleiro ou abrindo a partida salva.
    public private(set) var isPreparing = false
    public private(set) var isThinking = false
    public internal(set) var failure: String?
    /// A sala em que esta partida acontece, ou `nil` quando se joga só neste Mac.
    public internal(set) var room: RoomRole?
    /// Em sala, se a mesa espera por quem está neste Mac.
    var isMyTurn = false

    @ObservationIgnored let game: String
    @ObservationIgnored let store: SaveStore
    @ObservationIgnored private let computer: ComputerTurn<R>?
    @ObservationIgnored private var epoch = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var needsSave = false
    @ObservationIgnored private(set) var isOpen = false
    /// Como este jogo se joga em sala, se ele sabe.
    @ObservationIgnored let roomPlay = RoomPlay<R>.find()
    /// A partida de verdade, só no Mac que abriu a sala. `match` é o que se vê do lugar dele.
    @ObservationIgnored var table: Match<R>?
    @ObservationIgnored var tableID: UInt64 = 0
    /// Quem já pediu para seguir depois de uma pausa, e a jogada que segue.
    @ObservationIgnored var ready: Set<UUID> = []
    @ObservationIgnored var readyMove: R.Move?
    /// Quantas posições de `match` vieram da sala; a seguinte pode ser só prevista.
    @ObservationIgnored var confirmed = 0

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
    public var acceptsInput: Bool {
        match != nil && !isPreparing && !isThinking && !status.isFinished && (room == nil || isMyTurn)
    }
    // Em sala uma jogada feita é de todos: não se desfaz nem se recomeça.
    public var canUndo: Bool { room == nil && !isPreparing && match?.canUndo == true }
    public var canRestart: Bool { room == nil && !isPreparing && match?.canRestart == true }
    public var canRedo: Bool { room == nil && !isPreparing && match?.canRedo == true }

    // MARK: Comandos

    /// Continua a partida salva ou começa outra. A `GameScaffold` chama isto ao aparecer.
    public func open() {
        isOpen = true
        if room == nil, let guest = RoomCenter.shared.guest, guest.info?.game == game { return join(guest) }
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
        if room != nil { RoomCenter.shared.leave() } else { RoomCenter.shared.leave(game: game) }
        stopWork()
        isPreparing = false
        flush()
    }

    public func newGame(options: R.Options? = nil, seed: UInt64 = .random(in: .min ... .max)) {
        let options = options ?? self.options
        switch room {
        case .host(let room): return startTable(in: room, options: options, seed: seed)
        case .guest: return
        case nil: break
        }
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
        if room != nil { return playInRoom(move) }
        guard acceptsInput, var next = match, next.play(move) else { return false }
        change(to: next)
        return true
    }

    /// Joga uma sequência que é consequência da última jogada, como completar a paciência.
    /// Qualquer ação do usuário interrompe a sequência; Desfazer volta tudo de uma vez.
    public func playAutomatically(_ moves: [R.Move], every interval: Duration = .milliseconds(80)) {
        guard acceptsInput, !moves.isEmpty else { return }
        guard room == nil else { return playAutomaticallyInRoom(moves, every: interval) }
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

    func stopWork() {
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

    func prepare(
        _ make: @escaping @Sendable () throws -> Match<R>, then finish: ((Match<R>) -> Void)? = nil
    ) {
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
            case .success(let match): if let finish { finish(match) } else { self.change(to: match) }
            case .failure: self.failure = "Não foi possível criar este jogo. Tente outras opções."
            }
        }
    }

    func resumeComputer() {
        // Quem entrou em uma sala nunca chama o computador: isso é do Mac que a abriu, com a partida de verdade.
        guard isOpen, !isThinking, !isPreparing, let computer, let match = room == nil ? match : table,
              !match.status.isFinished, !isPersonsTurn(in: match.state),
              let decide = computer.decision(match.state, match.options)
        else { return }
        stopWork()
        isThinking = true
        let ticket = epoch
        // Mesma partida, mesma posição, mesmo sorteio.
        let seed = match.seed ^ (UInt64(match.cursor) &* 0x9E37_79B9_7F4A_7C15)
        let job = Task.detached(priority: .userInitiated) {
            var random = SeededGenerator(seed: seed)
            return try decide(&random)
        }
        work = Task { [weak self] in
            async let pause: Void? = try? Task.sleep(for: computer.pause)
            let result = await withTaskCancellationHandler { await job.result } onCancel: { job.cancel() }
            _ = await pause
            guard let self, self.epoch == ticket else { return }
            self.isThinking = false
            if self.table != nil, case .success(let move) = result, self.advance(move, by: .computer) { return }
            guard self.table == nil, case .success(let move) = result, var next = self.match, next.play(move, by: .computer) else {
                assertionFailure("O computador falhou ou escolheu uma jogada ilegal.")
                self.failure = "O computador não conseguiu jogar. Desfaça a última jogada ou comece outra partida."
                return
            }
            self.change(to: next)
        }
    }

    // MARK: Salvar

    var savedOptions: R.Options? {
        get { store.savedOptions(for: game, rulesVersion: R.rulesVersion) }
        set { store.saveOptions(newValue, for: game, rulesVersion: R.rulesVersion) }
    }

    /// Grava meio segundo depois da primeira mudança. As seguintes não adiam a gravação: numa sequência rápida de
    /// jogadas do computador, ela nunca chegaria.
    private func scheduleSave() {
        needsSave = true
        guard saving == nil else { return }
        saving = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { self?.flush() }
        }
    }

    /// Grava já. Uma partida terminada não fica salva.
    public func flush() {
        saving?.cancel()
        saving = nil
        guard needsSave, let match else { return }
        needsSave = false
        if match.status.isFinished {
            store.remove(game)
        } else if let data = try? match.encoded(game: game) {
            try? store.write(data, for: game)
        }
    }
}
