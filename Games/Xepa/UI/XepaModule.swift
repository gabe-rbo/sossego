import ArcadeKit
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import XepaRules

public enum XepaModule: GameModule {
    public static let info = GameInfo(
        id: "xepa",
        title: "Xepa",
        tagline: "Fim de feira: as verduras passadas atacam. Fuja, revide e cresça.",
        family: .action,
        rules: [
            "Você só anda. As armas disparam sozinhas, cada uma do seu jeito.",
            "Quem cai deixa **sementes**. Junte para subir de nível e escolher uma carta: arma nova, apetrecho ou melhoria.",
            "Cabem quatro armas e quatro apetrechos. Cada arma combina com um apetrecho.",
            "Arma no nível 6 com o apetrecho dela vira **especial** no próximo **caixote**. Os gigantes, os maiores da multidão, deixam caixotes.",
            "**Pastel** recupera vida, **apito** puxa todas as sementes, **rojão** derruba os pequenos da tela.",
            "Uma faixa vermelha no chão avisa que alguém vai investir. Saia da frente.",
            "Aguente dez minutos e derrube a **Jacona**. No **Sem fim**, a feira continua depois dela.",
            "Perder também rende **trocados**, que compram melhorias e novos feirantes na barraca.",
        ],
        controls: [
            "**Setas** ou **WASD** andam.",
            "Com o mouse: um clique faz andar atrás do ponteiro, e outro para. Segurar o botão também serve.",
            "Nas cartas: clique, ou **1** a **4**, ou setas e **Espaço**. **R** troca as cartas.",
            "**P** pausa.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { XepaScreen(store: store) }

    public static func makeArtwork() -> some View { XepaArtwork() }
}

/// O arquivo da barraca, ao lado das opções guardadas.
struct StallStore {
    private let store: SaveStore
    private static let file = "xepa-barraca"

    init(store: SaveStore) { self.store = store.preferences }

    func load() -> StallProgress {
        guard let saved = store.read(Self.file).flatMap({ try? JSONDecoder().decode(StallProgress.self, from: $0) }),
              saved.talents.count == Talent.allCases.count else { return StallProgress() }
        return saved
    }

    func save(_ progress: StallProgress) {
        if let data = try? JSONEncoder().encode(progress) { try? store.write(data, for: Self.file) }
    }
}

private struct XepaScreen: View {
    @State private var session: RealtimeSession<XepaRules>
    @State private var progress: StallProgress
    /// O que está escolhido na barraca para a próxima partida.
    @State private var plan: XepaOptions
    @State private var chimes = Chimes()
    /// A barraca aparece ao abrir o jogo. Nas medições em segundo plano, vai direto ao campo.
    @State private var isShowingStall = !UserDefaults.standard.bool(forKey: "RodarEmSegundoPlano")
    /// A partida criada ao abrir a tela já foi posta em espera.
    @State private var isSettled = false
    @State private var ongoing: String?
    @State private var opened: Venue?
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    @AppStorage("xepa-som") private var hasSound = false
    private let file: StallStore
    private let records: ScoreRecords

    init(store: SaveStore) {
        let session = RealtimeSession<XepaRules>(game: XepaModule.info.id, store: store)
        _session = State(initialValue: session)
        file = StallStore(store: store)
        records = ScoreRecords(game: XepaModule.info.id, store: store)
        _progress = State(initialValue: file.load())
        _plan = State(initialValue: session.options)
    }

    var body: some View {
        RealtimeScaffold(
            XepaModule.info, session: session,
            caption: { state in "\(state.options.hero.name) · \(state.options.venue.name) · \(state.options.difficulty.name)" },
            result: result,
            board: { _, _ in XepaBoard(session: session, chimes: chimes) },
            optionsForm: optionsForm)
        .overlay {
            if session.status.isFinished, !session.isPreparing, !isShowingStall {
                Button("Barraca e melhorias", systemImage: "cart.fill") { showStall() }
                    .buttonStyle(.glassProminent)
                    .controlSize(.extraLarge)
            }
        }
        .overlay {
            if isShowingStall {
                StallView(
                    progress: $progress, options: $plan, ongoing: ongoing, best: { records.best($0.recordMode) },
                    onContinue: {
                        isShowingStall = false
                        session.resume()
                    },
                    onPlay: play)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Toggle("Som", systemImage: hasSound ? "speaker.wave.2" : "speaker.slash", isOn: $hasSound)
                    .help(hasSound ? "Desligar o som" : "Ligar o som")
                Button("Barraca", systemImage: "cart") { isShowingStall ? (isShowingStall = false) : showStall() }
                    .help(isShowingStall ? "Voltar ao campo" : "Feirantes, lugares e melhorias")
            }
        }
        .onChange(of: hasSound, initial: true) { chimes.isEnabled = hasSound }
        .onDisappear { chimes.rest() }
        .onChange(of: session.hasRun, initial: true) {
            // Uma partida salva abre sem passar por `isPreparing` nem mudar de estado.
            readRecord()
            settle()
        }
        .onChange(of: isShowingStall) { useTalents() }
        .onChange(of: session.isRunning) {
            // Continuar pela barra de ferramentas também fecha a barraca.
            if session.isRunning, isShowingStall { isSettled ? (isShowingStall = false) : settle() }
        }
        .onChange(of: session.isPreparing) {
            guard !session.isPreparing else {
                // Quem larga uma partida no meio leva o que já tinha ganhado.
                if !session.status.isFinished, let state = session.run?.state, state.seconds >= 30 { bank() }
                return
            }
            readRecord()
            opened = nil
            plan = session.options
            useTalents()
        }
        .onChange(of: session.status) {
            if session.status.isFinished { bank() } else { readRecord() }
        }
        .onChange(of: progress) { file.save(progress) }
    }

    /// Ao abrir, a partida espera atrás da barraca em vez de andar escondida.
    private func settle() {
        guard session.hasRun, !isSettled, isShowingStall else { return }
        if session.isRunning { session.pause() }
        plan = session.options
        if !progress.heroes.contains(plan.hero) { plan.hero = .nair }
        if !progress.venues.contains(plan.venue) { plan.venue = .square }
        refreshOngoing()
        Task { isSettled = true }
    }

    private func readRecord() { best = records.best(session.options.recordMode) }

    /// Uma partida que mal começou usa as melhorias de agora, venha ela da barraca, de "Jogar de novo" ou da que
    /// esperava atrás da barraca enquanto a pessoa comprava.
    private func useTalents() {
        guard !isShowingStall, !session.isPreparing, let state = session.run?.state, state.seconds == 0, !session.status.isFinished,
              state.options.talents != progress.talents else { return }
        var options = state.options
        options.talents = progress.talents
        session.newGame(options: options)
    }

    private func refreshOngoing() {
        ongoing = session.run.flatMap { run in
            guard run.state.tick > 0, !run.status.isFinished else { return nil }
            return "\(run.state.options.hero.name), \(TopValues(run.state).clock)"
        }
    }

    private func showStall() {
        session.pause()
        refreshOngoing()
        isShowingStall = true
    }

    private func play() {
        isShowingStall = false
        plan.talents = progress.talents
        session.newGame(options: plan)
    }

    private func bank() {
        guard let state = session.run?.state else { return }
        opened = progress.record(state)
        records.submit(state.score, mode: state.options.recordMode)
    }

    private func result(_ state: XepaState, _ outcome: GameOutcome) -> GameResult {
        let points = state.score > best ? "\(state.score.formatted()) pontos, seu novo recorde." : "\(state.score.formatted()) pontos. O recorde é \(best.formatted())."
        var text = "\(TopValues(state).clock) de feira, nível \(state.level). \(points) Você ganhou \(state.payout) trocados."
        if let opened { text += " Lugar novo: \(opened.name)." }
        guard outcome == .solved else { return GameResult("A xepa venceu", text, symbol: "carrot.fill") }
        return GameResult(state.options.mode == .endless ? "Que feira!" : "A Jacona caiu!", text, symbol: "trophy.fill")
    }

    @ViewBuilder private func optionsForm(_ options: Binding<XepaOptions>) -> some View {
        Picker("Feirante", selection: options.hero) {
            ForEach(progress.heroes, id: \.self) { Text($0.name).tag($0) }
        }
        .onAppear { options.wrappedValue.talents = progress.talents }
        Picker("Lugar", selection: options.venue) {
            ForEach(progress.venues, id: \.self) { Text($0.name).tag($0) }
        }
        Picker("Dificuldade", selection: options.difficulty) {
            ForEach(Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Picker("Duração", selection: options.mode) {
            ForEach(Mode.allCases, id: \.self) { Text($0.name).tag($0) }
        }
    }
}
