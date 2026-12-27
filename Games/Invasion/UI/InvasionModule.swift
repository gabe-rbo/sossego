import ArcadeKit
import ChimeKit
import InvasionRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum InvasionModule: GameModule {
    public static let info = GameInfo(
        id: "invasion",
        title: "Cerco",
        tagline: "Segure as fileiras de insetos que descem.",
        family: .action,
        rules: [
            "Os insetos marcham de um lado para o outro e descem a cada volta. Não deixe que cheguem ao chão.",
            "Pontos: **30** pelos da fileira de cima, **20** pelos do meio, **10** pelos de baixo "
                + "e **150** pelo vaga-lume que passa no alto.",
            "Quanto menos insetos, mais depressa eles andam.",
            "As barreiras protegem das sementes que caem, mas também param os seus tiros.",
        ],
        controls: [
            "O canhão segue o mouse, ou anda com as setas e com **A** e **D**.",
            "Segure o botão do mouse, **Espaço** ou **↑** para atirar.",
            "**P** pausa e continua.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { InvasionScreen(store: store) }

    public static func makeArtwork() -> some View { InvasionArtwork() }
}

private struct InvasionScreen: View {
    @State private var session: RealtimeSession<InvasionRules>
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords
    @State private var chimes = Chimes()
    @AppStorage("invasion-som") private var hasSound = false

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: InvasionModule.info.id, store: store))
        records = ScoreRecords(game: InvasionModule.info.id, store: store)
    }

    var body: some View {
        RealtimeScaffold(
            InvasionModule.info, session: session,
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
                InvasionBoard(session: session)
                    .background {
                        if hasSound {
                            Live(session) { state, _ in
                                InvasionSounds(chimes: chimes, values: .init(state)).equatable()
                            }
                        }
                    }
            },
            optionsForm: { options in
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(InvasionOptions.Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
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
