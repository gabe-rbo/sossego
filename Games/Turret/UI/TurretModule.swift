import ArcadeKit
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import TurretRules

public enum TurretModule: GameModule {
    public static let info = GameInfo(
        id: "turret",
        title: "Torreão",
        tagline: "Assente pedras numa torre que dá a volta.",
        family: .action,
        rules: [
            "As pedras descem numa **torre redonda**: o que passa de um lado volta pelo outro.",
            "Uma **fiada completa**, a volta inteira, sai da torre, e o que está acima dela desce.",
            "Várias fiadas de uma vez valem mais. A cada 6 fiadas as pedras descem mais depressa.",
            "A obra acaba quando uma pedra nova não cabe no alto.",
        ],
        controls: [
            "**←** e **→** (ou **A** e **D**) levam a pedra ao redor da torre.",
            "**↑**, **W** ou **X** giram a pedra; **Z** gira ao contrário.",
            "**↓** ou **S** desce mais depressa; **Espaço** assenta de uma vez.",
            "Com o mouse, a pedra segue o ponteiro: **clique** para girar e **arraste para baixo** (ou clique "
                + "com dois dedos) para assentar.",
            "**P** pausa e continua.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { TurretScreen(store: store) }

    public static func makeArtwork() -> some View { TurretArtwork() }
}

private struct TurretScreen: View {
    @State private var session: RealtimeSession<TurretRules>
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords
    @State private var chimes = Chimes()
    @AppStorage("turret-som") private var hasSound = false

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: TurretModule.info.id, store: store))
        records = ScoreRecords(game: TurretModule.info.id, store: store)
    }

    var body: some View {
        RealtimeScaffold(
            TurretModule.info, session: session,
            caption: { state in
                "Fiadas \(state.courses) · Pontos \(state.score) · Recorde \(max(best, state.score))"
            },
            result: { state, _ in
                if state.score > best {
                    GameResult("Novo recorde!", "\(quantity(state.score, "ponto", "pontos")) e \(quantity(state.courses, "fiada", "fiadas")).",
                               symbol: "trophy.fill")
                } else {
                    GameResult("Fim da obra", "\(quantity(state.score, "ponto", "pontos")). O recorde é \(best).", symbol: "flag.checkered")
                }
            },
            board: { _, _ in
                TurretBoard(session: session)
                    .background {
                        if hasSound {
                            Live(session) { state, _ in
                                TurretSounds(chimes: chimes, values: .init(state)).equatable()
                            }
                        }
                    }
            },
            optionsForm: { options in
                Picker("Ritmo", selection: options.pace) {
                    ForEach(TurretOptions.Pace.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Torre", selection: options.width) {
                    ForEach(TurretOptions.Width.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Pedras", selection: options.stones) {
                    ForEach(TurretOptions.Stones.allCases, id: \.self) { Text($0.name).tag($0) }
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
