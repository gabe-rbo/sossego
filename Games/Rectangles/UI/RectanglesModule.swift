import ChimeKit
import RectanglesRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum RectanglesModule: GameModule {
    public static let info = GameInfo(
        id: "rectangles",
        title: "Retângulos",
        tagline: "Corte o papel em retângulos do tamanho certo.",
        family: .logic,
        rules: [
            "Divida o tabuleiro inteiro em **retângulos**, sem sobra nem sobreposição. Quadrados também valem.",
            "Cada retângulo contém **um número só**, em qualquer casa dele.",
            "O número é a **área**: quantas casas o retângulo tem.",
        ],
        controls: [
            "Arraste de um canto ao outro para pôr um retângulo. A etiqueta mostra quantas casas ele tem.",
            "Também dá para clicar em um canto e depois no canto oposto.",
            "Clique em um retângulo pronto para tirá-lo. Um retângulo novo toma o lugar dos que ele cobre.",
            "No teclado, use as setas e **Espaço** nos dois cantos, **Apagar** para tirar e **Esc** para desistir.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { RectanglesScreen(store: store) }
    public static func makeArtwork() -> some View { RectanglesArtwork() }
}

private struct RectanglesScreen: View {
    @State private var session: GameSession<RectanglesRules>
    @State private var hints: HintAssistant<RectanglesRules, RectanglesHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<RectanglesRules>(game: RectanglesModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: RectanglesRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { RectanglesAnalysis(of: $0) }

        GameScaffold(
            RectanglesModule.info, session: session,
            caption: { state in caption(state, analysis ?? RectanglesAnalysis(of: state)) },
            result: { state, _ in GameResult("Papel cortado", "Os \(state.pieces.count) retângulos têm a área certa.") },
            board: { state in
                RectanglesBoardView(
                    state: state, analysis: analysis ?? RectanglesAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(RectanglesSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(RectanglesDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in .tally(old.pieces.count, new.pieces.count) }
    }

    private func caption(_ state: RectanglesState, _ analysis: RectanglesAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + "\(analysis.pieces.count { $0 == .right }) de \(state.board.numbers.count { $0 != nil }) retângulos"
    }
}
