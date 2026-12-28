import ArcadeKit
import ChimeKit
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
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)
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
        .sounds(chimes, music: music, in: session, watch: SoundFacts.init) { old, new in
            if new.isFresh { return nil }
            if new.lives < old.lives { return .refuse }
            if new.wave > old.wave { return .turn }
            return new.spent > old.spent ? .place : new.spent < old.spent ? .lift : nil
        }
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
        let score = state.score.formatted(.number.locale(.init(identifier: "pt_BR")))
        let points = state.score > best ? "\(score) pontos, seu novo recorde." : "\(score) pontos. O recorde é \(best.formatted(.number.locale(.init(identifier: "pt_BR"))))."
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
        Text(options.wrappedValue.difficulty.note).font(.subheadline).foregroundStyle(Theme.quietInk)
        Picker("Modo", selection: options.mode) {
            ForEach(Mode.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Text(options.wrappedValue.mode.note).font(.subheadline).foregroundStyle(Theme.quietInk)
        Picker("Quintal", selection: options.yard) {
            ForEach(Yard.allCases, id: \.self) { Text($0.name).tag($0) }
        }
    }
}

/// O que se ouve: torres erguidas, melhoradas e vendidas, ondas que começam e vidas perdidas. Tiros e quedas são
/// tantos que cansariam.
private struct SoundFacts: Equatable {
    let spent, wave, lives: Int
    let isFresh: Bool

    init(_ state: QuintalState) {
        spent = state.towers.reduce(0) { $0 + $1.spent }
        wave = state.wave
        lives = state.lives
        isFresh = state.tick == 0
    }
}
