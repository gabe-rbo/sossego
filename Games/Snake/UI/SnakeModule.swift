import ArcadeKit
import ChimeKit
import SnakeRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum SnakeModule: GameModule {
    public static let info = GameInfo(
        id: "snake",
        title: "Cobrinha",
        tagline: "Coma, cresça e não bata em si mesma.",
        family: .action,
        rules: [
            "A cobra anda sem parar. Cada fruta vale **1 ponto** e faz a cobra crescer.",
            "De vez em quando aparece uma **estrela**, que vale 5 pontos e some depois de alguns segundos.",
            "A partida acaba se a cobra bater em si mesma ou na parede. Quem ocupa o campo todo vence.",
        ],
        controls: [
            "Vire com as **setas** ou **W A S D**. Até três curvas ficam na fila.",
            "Com o mouse, clique do lado para onde a cobra deve virar.",
            "**Espaço** ou **P** pausa e continua.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { SnakeScreen(store: store) }

    public static func makeArtwork() -> some View { SnakeArtwork() }
}

private struct SnakeScreen: View {
    @State private var session: RealtimeSession<SnakeRules>
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords
    @State private var chimes = Chimes()
    @AppStorage("snake-som") private var hasSound = false

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: SnakeModule.info.id, store: store))
        records = ScoreRecords(game: SnakeModule.info.id, store: store)
    }

    var body: some View {
        RealtimeScaffold(
            SnakeModule.info, session: session,
            caption: { state in "Pontos \(state.score) · Recorde \(max(best, state.score))" },
            result: { state, outcome in
                if outcome == .solved {
                    GameResult("Campo cheio!", "Você ocupou o campo inteiro com \(quantity(state.score, "ponto", "pontos")).")
                } else if state.score > best {
                    GameResult("Novo recorde!", "\(quantity(state.score, "ponto", "pontos")).", symbol: "trophy.fill")
                } else {
                    GameResult("Fim de jogo", "\(quantity(state.score, "ponto", "pontos")). O recorde é \(best).", symbol: "flag.checkered")
                }
            },
            board: { _, _ in
                SnakeBoard(session: session)
                    .background {
                        if hasSound {
                            Live(session) { state, _ in
                                SnakeSounds(chimes: chimes, values: .init(state)).equatable()
                            }
                        }
                    }
            },
            optionsForm: { options in
                Picker("Velocidade", selection: options.speed) {
                    ForEach(SnakeOptions.Speed.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Campo", selection: options.field) {
                    ForEach(SnakeOptions.Field.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Sem paredes", isOn: options.wraps)
                Toggle("Acelerar aos poucos", isOn: options.accelerates)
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
