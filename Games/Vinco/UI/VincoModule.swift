import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import VincoRules

public enum VincoModule: GameModule {
    public static let info = GameInfo(
        id: "vinco",
        title: "Vinco",
        tagline: "Dobre a folha até ela caber no tracejado.",
        family: .logic,
        rules: [
            "Dobre a folha de papel até ela **ficar no formato** do tracejado. Em **Caber dentro**, basta que nenhum pedaço fique para fora.",
            "Cada dobra leva **todas as camadas** que estão daquele lado da reta. Não dá para dobrar só a de cima.",
            "As retas podem ser em pé, deitadas ou diagonais, e passam pelos pontinhos da mesa.",
            "O papel não pode sair da mesa.",
            "As dobras são contadas. Sempre há um jeito, e o mínimo anunciado é mesmo o menor possível.",
        ],
        controls: [
            "Arraste uma ponta do papel até onde ela deve ir. A dobra aparece enquanto você arrasta e só vale ao soltar.",
            "Para desistir da dobra, aperte **Esc** ou volte ao ponto de partida.",
            "No teclado, as setas movem a reta, **R** gira, **T** troca o lado que dobra e **Espaço** dobra.",
            "**Dica** (tecla **H**) mostra uma dobra que leva até o fim, ou quantas abrir se não houver mais saída. Peça outra vez para aplicá-la.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { VincoScreen(store: store) }
    public static func makeArtwork() -> some View { VincoArtwork() }
}

private struct VincoScreen: View {
    @State private var session: GameSession<VincoRules>
    @State private var hints: HintAssistant<VincoRules, VincoHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<VincoRules>(game: VincoModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: VincoRules.hint))
    }

    var body: some View {
        GameScaffold(
            VincoModule.info, session: session,
            caption: { state in "Mínimo de \(state.minimum) dobras · \(session.options.level.title)" },
            result: result,
            board: { state in
                VincoBoardView(state: state, hints: hints, session: session) { chimes.play(.refuse) }
            },
            optionsForm: { options in
                Picker("O papel deve", selection: options.goal) {
                    ForEach(VincoGoal.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Mínimo de dobras", selection: options.folds) {
                    ForEach(VincoOptions.foldCounts, id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Dobras de sobra", selection: options.spare) {
                    ForEach(VincoSpare.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.level) {
                    ForEach(VincoLevel.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in new.trail.count > old.trail.count ? .card : .lift }
    }

    private func result(_ state: VincoState, _ outcome: GameOutcome) -> GameResult {
        guard outcome == .solved else {
            return GameResult("As dobras acabaram", "Desfaça algumas para tentar outro caminho.", symbol: "arrow.uturn.backward")
        }
        let count = quantity(state.trail.count, "dobra", "dobras")
        return GameResult(
            state.goal == .shape ? "No formato certo" : "Coube",
            state.trail.count == state.minimum ? "Em \(count), o menor número possível." : "Em \(count). Dá para fazer em \(state.minimum).")
    }
}
