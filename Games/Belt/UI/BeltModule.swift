import ArcadeKit
import ChimeKit
import BeltRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum BeltModule: GameModule {
    public static let info = GameInfo(
        id: "belt",
        title: "Cinturão",
        tagline: "Pilote a nave e abra caminho entre as pedras.",
        family: .action,
        rules: [
            "Quebre as pedras. Cada uma se parte em duas menores, e as **pequenas somem**.",
            "Pontos: 20 pela grande, 50 pela média, 100 pela pequena e **250 pelo drone**.",
            "O campo dá a volta: o que sai por um lado entra pelo outro.",
            "A cada 5.000 pontos você ganha uma vida. A nave que volta fica protegida por um instante.",
        ],
        controls: [
            "**Setas** ou **A D** giram, **↑** ou **W** acelera e **Espaço** atira.",
            "**↓** ou **S** dá um salto de emergência para um ponto sorteado, que depois precisa recarregar.",
            "Com o mouse, a nave olha para o ponteiro. Segure o botão para atirar e o **botão direito** para acelerar.",
            "**P** pausa e continua.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { BeltScreen(store: store) }

    public static func makeArtwork() -> some View { BeltArtwork() }
}

private struct BeltScreen: View {
    @State private var session: RealtimeSession<BeltRules>
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords
    @State private var chimes = Chimes()
    @AppStorage("belt-som") private var hasSound = false

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: BeltModule.info.id, store: store))
        records = ScoreRecords(game: BeltModule.info.id, store: store)
    }

    var body: some View {
        RealtimeScaffold(
            BeltModule.info, session: session,
            caption: { state in "Onda \(state.wave) · Pontos \(state.score) · Recorde \(max(best, state.score))" },
            result: { state, _ in
                if state.score > best {
                    GameResult("Novo recorde!", "\(quantity(state.score, "ponto", "pontos")), até a onda \(state.wave).",
                               symbol: "trophy.fill")
                } else {
                    GameResult("Fim de jogo", "\(quantity(state.score, "ponto", "pontos")). O recorde é \(best).", symbol: "flag.checkered")
                }
            },
            board: { _, _ in
                BeltBoard(session: session)
                    .background {
                        if hasSound {
                            Live(session) { state, _ in
                                BeltSounds(chimes: chimes, values: .init(state)).equatable()
                            }
                        }
                    }
            },
            optionsForm: { options in
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(BeltOptions.Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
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
