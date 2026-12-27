import ArcadeKit
import ChimeKit
import PantryRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum PantryModule: GameModule {
    public static let info = GameInfo(
        id: "pantry",
        title: "Despensa",
        tagline: "Junte os farelos sem cair nas patas dos gatos.",
        family: .action,
        rules: [
            "Junte **todos os farelos** para passar à despensa seguinte. São três, cada vez mais movimentadas.",
            "**Mingau** vem direto, **Fumaça** tenta chegar antes aonde você vai, **Canela** vigia os sininhos e "
                + "**Pingo** passeia até sentir o seu cheiro. De vez em quando um deles cochila.",
            "O **sininho** assusta os gatos por uns segundos: encoste num gato assustado para mandá-lo ao cesto.",
            "As **tocas** levam de uma boca à outra com as mesmas marcas. Gato não passa por elas.",
            "O **queijo** aparece duas vezes por fase onde você começou e vale 100 pontos.",
            "Você tem três vidas.",
        ],
        controls: [
            "Vire com as **setas** ou **W A S D**. A virada fica guardada até a passagem aparecer.",
            "Ou **clique** num lugar, e o camundongo vai até lá pelo caminho mais curto.",
            "**Espaço** ou **P** pausa e continua.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { PantryScreen(store: store) }

    public static func makeArtwork() -> some View { PantryArtwork() }
}

private struct PantryScreen: View {
    @State private var session: RealtimeSession<PantryRules>
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords
    @State private var chimes = Chimes()
    @AppStorage("pantry-som") private var hasSound = false

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: PantryModule.info.id, store: store))
        records = ScoreRecords(game: PantryModule.info.id, store: store)
    }

    var body: some View {
        RealtimeScaffold(
            PantryModule.info, session: session,
            caption: { state in
                "Fase \(state.level) · Vidas \(state.lives) · Pontos \(state.score) · "
                    + "Recorde \(max(best, state.score))"
            },
            result: { state, _ in
                if state.score > best {
                    GameResult("Novo recorde!", "\(quantity(state.score, "ponto", "pontos")), até a fase \(state.level).",
                               symbol: "trophy.fill")
                } else {
                    GameResult("Fim de jogo", "\(quantity(state.score, "ponto", "pontos")). O recorde é \(best).", symbol: "flag.checkered")
                }
            },
            board: { _, _ in
                PantryBoard(session: session)
                    .background {
                        if hasSound {
                            Live(session) { state, _ in
                                PantrySounds(chimes: chimes, values: .init(state)).equatable()
                            }
                        }
                    }
            },
            optionsForm: { options in
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(PantryOptions.Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
                }
            })
        .toolbar {
            ToolbarItem {
                Toggle("Som", systemImage: hasSound ? "speaker.wave.2" : "speaker.slash", isOn: $hasSound)
                    .help(hasSound ? "Desligar o som" : "Ligar o som")
            }
        }
        .onChange(of: hasSound, initial: true) { chimes.isEnabled = hasSound }
        .onDisappear { chimes.rest() }
        .onChange(of: session.isPreparing, initial: true) {
            if !session.isPreparing { best = records.best(session.options.recordMode) }
        }
        .onChange(of: session.status) {
            if !session.status.isFinished {
                best = records.best(session.options.recordMode)
            } else if let score = session.run?.state.score {
                records.submit(score, mode: session.options.recordMode)
            }
        }
        .onChange(of: session.options) { best = records.best(session.options.recordMode) }
    }
}
