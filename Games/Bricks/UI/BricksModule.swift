import ArcadeKit
import ChimeKit
import BricksRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum BricksModule: GameModule {
    public static let info = GameInfo(
        id: "bricks",
        title: "Quebra-muro",
        tagline: "Rebata a bola e derrube o muro.",
        family: .action,
        rules: [
            "Não deixe a bola passar pela raquete. Cada golpe num tijolo vale **10 pontos**.",
            "Tijolos com riscos aguentam dois ou três golpes; os de rebites não quebram.",
            "O ponto da raquete em que a bola bate decide o ângulo de saída.",
            "Alguns tijolos soltam prêmios: **raquete larga**, **três bolas**, **bola lenta** e **vida extra**.",
            "São 8 fases. No modo sem fim elas se repetem, cada vez mais depressa.",
        ],
        controls: [
            "A raquete segue o mouse, ou anda com as setas e com **A** e **D**.",
            "Clique ou aperte **Espaço** para lançar. A bola sai sozinha depois de alguns segundos.",
            "**P** pausa e continua.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { BricksScreen(store: store) }

    public static func makeArtwork() -> some View { BricksArtwork() }
}

private struct BricksScreen: View {
    @State private var session: RealtimeSession<BricksRules>
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords
    @State private var chimes = Chimes()
    @AppStorage("bricks-som") private var hasSound = false

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: BricksModule.info.id, store: store))
        records = ScoreRecords(game: BricksModule.info.id, store: store)
    }

    var body: some View {
        RealtimeScaffold(
            BricksModule.info, session: session,
            caption: { state in
                "Fase \(state.level + 1) · Pontos \(state.score) · Recorde \(max(best, state.score))"
            },
            result: { state, outcome in
                let record = state.score > best ? " É o novo recorde!" : ""
                return if outcome == .solved {
                    GameResult("Muros derrubados!", "\(quantity(state.score, "ponto", "pontos")).\(record)", symbol: "trophy.fill")
                } else {
                    GameResult("Fim de jogo", "\(quantity(state.score, "ponto", "pontos")), na fase \(state.level + 1).\(record)",
                               symbol: "flag.checkered")
                }
            },
            board: { _, _ in
                BricksBoard(session: session)
                    .background {
                        if hasSound {
                            Live(session) { state, _ in
                                BricksSounds(chimes: chimes, values: .init(state)).equatable()
                            }
                        }
                    }
            },
            optionsForm: { options in
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(BricksOptions.Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Sem fim", isOn: options.endless)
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
