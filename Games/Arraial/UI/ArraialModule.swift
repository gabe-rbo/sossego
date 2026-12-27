import ArraialRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum ArraialModule: GameModule {
    public static let info = GameInfo(
        id: "arraial",
        title: "Arraial",
        tagline: "Erga torres na estrada e segure as criaturas da mata.",
        family: .action,
        rules: [
            "As criaturas seguem a estrada até o arraial. Cada uma que chega tira vidas; os chefes tiram todas.",
            "**Atalaia** atira depressa e acerta quem voa. **Quartel** põe três guardas no caminho. "
                + "**Benzedeira** fere com magia, que atravessa couraça. **Bombarda** atinge vários no chão.",
            "Depois do nível 3, cada torre escolhe um entre dois ofícios.",
            "O herói ganha níveis durante a fase e volta sozinho 15 segundos depois de cair.",
            "Chamar uma onda antes da hora rende uma moeda por segundo adiantado e apressa os poderes.",
            "Termine com 18 vidas ou mais para ganhar três estrelas. Vencer no Difícil dá mais uma. "
                + "As estrelas compram melhorias permanentes.",
        ],
        controls: [
            "Clique em um terreno para construir, melhorar ou vender. Dá para construir com o jogo pausado.",
            "**Botão direito** manda o herói andar.",
            "**Q** temporal, **W** mutirão, **E** poder do herói, **H** mover o herói, **N** próxima onda, **P** pausa.",
            "Só no teclado: **setas** escolhem o terreno, **1** a **4** constroem ou escolhem o ofício, **U** melhora, "
                + "**T** muda o alvo ou a reunião, **X** vende. Na mira, setas movem e **Espaço** confirma.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { ArraialScreen(store: store) }

    public static func makeArtwork() -> some View { ArraialArtwork() }
}

/// O arquivo da campanha, ao lado das opções guardadas.
struct CampaignStore {
    private let store: SaveStore
    private static let file = "arraial-campanha"

    init(store: SaveStore) { self.store = store.preferences }

    func load() -> CampaignProgress {
        guard let saved = store.read(Self.file).flatMap({ try? JSONDecoder().decode(CampaignProgress.self, from: $0) }),
              saved.stars.count == Stage.all.count else { return CampaignProgress() }
        return saved
    }

    func save(_ progress: CampaignProgress) {
        if let data = try? JSONEncoder().encode(progress) { try? store.write(data, for: Self.file) }
    }
}

private struct ArraialScreen: View {
    @State private var session: RealtimeSession<ArraialRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)
    @State private var campaign: CampaignProgress
    /// A campanha aparece ao abrir o jogo. Nas medições em segundo plano, vai direto ao campo.
    @State private var isShowingCampaign = !UserDefaults.standard.bool(forKey: "RodarEmSegundoPlano")
    /// A partida criada ao abrir a tela já foi posta em espera.
    @State private var isSettled = false
    @State private var ongoingStage: Int?
    @State private var newStars = 0
    private let file: CampaignStore

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: ArraialModule.info.id, store: store))
        file = CampaignStore(store: store)
        _campaign = State(initialValue: file.load())
    }

    var body: some View {
        RealtimeScaffold(
            ArraialModule.info, session: session, speeds: [1, 2, 3],
            caption: { state in "\(state.stage.name) · \(state.options.difficulty.name)" },
            result: result,
            board: { _, _ in ArraialBoard(session: session) },
            optionsForm: optionsForm)
        .sounds(chimes, music: music, in: session, watch: SoundFacts.init) { old, new in
            if new.isFresh { return nil }
            if new.lives < old.lives { return .refuse }
            if new.wave > old.wave { return .turn }
            return new.spent > old.spent ? .place : new.spent < old.spent ? .lift : nil
        }
        .overlay {
            if session.status.isFinished, !session.isPreparing, !isShowingCampaign { finishButtons }
        }
        .overlay {
            if isShowingCampaign {
                CampaignView(
                    progress: $campaign, ongoingStage: ongoingStage,
                    onContinue: {
                        isShowingCampaign = false
                        session.resume()
                    },
                    onPlay: play)
            }
        }
        .toolbar {
            ToolbarItem {
                Button("Campanha", systemImage: "map") { isShowingCampaign ? hideCampaign() : showCampaign() }
                    .help(isShowingCampaign ? "Voltar ao campo" : "Fases e melhorias")
            }
        }
        .onChange(of: session.hasRun, initial: true) { settle() }
        .onChange(of: session.isRunning) {
            // Continuar pela barra de ferramentas também fecha a campanha.
            if session.isRunning, isShowingCampaign { isSettled ? (isShowingCampaign = false) : settle() }
        }
        .onChange(of: session.status) { if case .finished(.solved) = session.status { recordVictory() } }
        .onChange(of: campaign) { file.save(campaign) }
    }

    /// Ao abrir, a partida espera atrás da campanha em vez de andar escondida.
    private func settle() {
        guard session.hasRun, !isSettled, isShowingCampaign else { return }
        if session.isRunning { session.pause() }
        refreshOngoing()
        Task { isSettled = true }
    }

    private func refreshOngoing() {
        ongoingStage = session.run.flatMap { run in
            run.state.hasStarted && !run.status.isFinished ? run.state.options.stage : nil
        }
    }

    private func showCampaign() {
        session.pause()
        refreshOngoing()
        isShowingCampaign = true
    }

    private func hideCampaign() { isShowingCampaign = false }

    private func play(_ stage: Int) {
        isShowingCampaign = false
        session.newGame(options: campaign.options(for: stage))
    }

    private func recordVictory() {
        guard let state = session.run?.state else { return }
        newStars = campaign.record(stage: state.options.stage, difficulty: state.options.difficulty, lives: state.lives)
    }

    private func result(_ state: ArraialState, _ outcome: GameOutcome) -> GameResult {
        guard outcome == .solved else {
            return GameResult("O arraial caiu", "Você segurou até a onda \(state.wave) de \(state.totalWaves).",
                              symbol: "house.slash.fill")
        }
        let stars = String(repeating: "★", count: state.stars) + String(repeating: "☆", count: 3 - state.stars)
        let gained = newStars > 0 ? " Você ganhou \(newStars) \(newStars == 1 ? "estrela" : "estrelas") para melhorias." : ""
        return GameResult("Arraial a salvo  \(stars)", "\(quantity(state.lives, "vida restante", "vidas restantes")).\(gained)", symbol: "trophy.fill")
    }

    private var finishButtons: some View {
        HStack(spacing: 12) {
            Button("Campanha e melhorias", systemImage: "map") { showCampaign() }.buttonStyle(.glass)
            if case .finished(.solved) = session.status, session.options.stage + 1 < Stage.all.count {
                Button("Próxima fase", systemImage: "arrow.right") { play(session.options.stage + 1) }
                    .buttonStyle(.glassProminent)
            }
        }
        .controlSize(.extraLarge)
    }

    @ViewBuilder private func optionsForm(_ options: Binding<ArraialOptions>) -> some View {
        Picker("Fase", selection: Binding { options.wrappedValue.stage } set: { stage in
            options.wrappedValue.stage = stage
            options.wrappedValue.talents = campaign.talents
        }) {
            ForEach(Stage.all.indices.filter(campaign.isUnlocked), id: \.self) { Text(Stage.all[$0].name).tag($0) }
        }
        Picker("Dificuldade", selection: options.difficulty) {
            ForEach(Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Picker("Herói", selection: options.hero) {
            ForEach(HeroKind.allCases, id: \.self) { Text($0.name).tag($0) }
        }
    }
}

/// O que se ouve: torres erguidas, melhoradas e vendidas, ondas que começam e vidas perdidas. Tiros e quedas são
/// tantos que cansariam.
private struct SoundFacts: Equatable {
    let spent, wave, lives: Int
    let isFresh: Bool

    init(_ state: ArraialState) {
        spent = state.towers.reduce(0) { $0 + ($1?.spent ?? 0) }
        wave = state.wave
        lives = state.lives
        isFresh = state.tick == 0
    }
}
