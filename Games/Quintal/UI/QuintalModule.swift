import ArcadeKit
import QuintalRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum QuintalModule: GameModule {
    public static let info = GameInfo(
        id: "quintal",
        title: "Quintal",
        tagline: "Monte um labirinto de torres e canse os bichos no caminho.",
        family: .action,
        rules: [
            "O quintal é aberto: as torres são as paredes. Quanto mais longo o caminho, mais tempo elas têm para atirar.",
            "Você nunca pode fechar a passagem. Se uma torre trancaria alguém, ela não entra, e a tela diz por quê.",
            "Os **pontinhos** mostram por onde os bichos vão, já contando a torre que você está para construir.",
            "**Mosquitos** voam reto, por cima do labirinto. Guarde esguichos e raquetes no meio do quintal.",
            "A cada dez ondas vem um **Besourão**, que leva cinco vidas.",
            "Antes da primeira onda, vender devolve tudo. Depois, três quartos do que foi gasto.",
            "**Clássico:** cada bicho rende moedas. **Cofrinho:** todas as moedas vêm no começo. **Sem fim:** as ondas não param.",
        ],
        controls: [
            "Escolha uma torre embaixo e clique no quintal. **Arraste** para erguer uma parede. Botão direito ou **Esc** cancela.",
            "Clique em uma torre pronta para melhorar, mudar o alvo ou vender. Dá para construir com o jogo pausado.",
            "**1** a **7** escolhem a torre, **setas** movem, **Espaço** constrói ou melhora.",
            "**U** melhora, **T** muda o alvo, **X** vende, **N** chama a próxima onda, **P** pausa.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { QuintalScreen(store: store) }

    public static func makeArtwork() -> some View { QuintalArtwork() }
}

private struct QuintalScreen: View {
    @State private var session: RealtimeSession<QuintalRules>
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: QuintalModule.info.id, store: store))
        records = ScoreRecords(game: QuintalModule.info.id, store: store)
    }

    var body: some View {
        RealtimeScaffold(
            QuintalModule.info, session: session, speeds: [1, 2, 3],
            caption: { state in "\(state.options.yard.name) · \(state.options.difficulty.name) · \(state.options.mode.name)" },
            result: result,
            board: { _, _ in QuintalBoard(session: session) },
            optionsForm: optionsForm)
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

    private func result(_ state: QuintalState, _ outcome: GameOutcome) -> GameResult {
        let score = state.score.formatted()
        let points = state.score > best ? "\(score) pontos, seu novo recorde." : "\(score) pontos. O recorde é \(best.formatted())."
        if outcome == .solved {
            return GameResult("Quintal a salvo!", "\(state.lives) \(state.lives == 1 ? "vida restante" : "vidas restantes"). \(points)",
                              symbol: "trophy.fill")
        }
        let reached = state.totalWaves.map { "Você segurou até a onda \(state.wave) de \($0)." } ?? "Você segurou até a onda \(state.wave)."
        return GameResult(state.options.mode == .endless ? "Fim da linha" : "Os bichos passaram", "\(reached) \(points)",
                          symbol: "ladybug.fill")
    }

    @ViewBuilder private func optionsForm(_ options: Binding<QuintalOptions>) -> some View {
        Picker("Dificuldade", selection: options.difficulty) {
            ForEach(Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Text(options.wrappedValue.difficulty.note).font(.caption).foregroundStyle(.secondary)
        Picker("Modo", selection: options.mode) {
            ForEach(Mode.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Text(options.wrappedValue.mode.note).font(.caption).foregroundStyle(.secondary)
        Picker("Quintal", selection: options.yard) {
            ForEach(Yard.allCases, id: \.self) { Text($0.name).tag($0) }
        }
    }
}
