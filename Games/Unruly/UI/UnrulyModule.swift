import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import UnrulyRules

public enum UnrulyModule: GameModule {
    public static let info = GameInfo(
        id: "unruly",
        title: "Binário",
        tagline: "Só 0 e 1, em equilíbrio, sem três seguidos.",
        family: .logic,
        rules: [
            "Preencha todas as casas com **0** ou **1**.",
            "Cada linha e cada coluna tem **metade de cada um**.",
            "**Nunca três iguais seguidos**, nem na linha nem na coluna.",
        ],
        controls: [
            "Clique em uma casa para alternar entre 0, 1 e vazia. O botão direito alterna na ordem contrária.",
            "As casas de fundo escuro já vêm prontas e não mudam.",
            "No teclado, use as setas e as teclas **0** e **1**. **Espaço** alterna e **Apagar** esvazia.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { UnrulyScreen(store: store) }
    public static func makeArtwork() -> some View { UnrulyArtwork() }
}

private struct UnrulyScreen: View {
    @State private var session: GameSession<UnrulyRules>
    @State private var hints: HintAssistant<UnrulyRules, UnrulyHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<UnrulyRules>(game: UnrulyModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: UnrulyRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { UnrulyAnalysis(of: $0) }

        GameScaffold(
            UnrulyModule.info, session: session,
            caption: { state in caption(state, analysis ?? UnrulyAnalysis(of: state)) },
            result: { _, _ in GameResult("Tudo em equilíbrio", "Metade de cada algarismo em toda fileira, sem três iguais seguidos.") },
            board: { state in
                UnrulyBoardView(
                    state: state, analysis: analysis ?? UnrulyAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(UnrulySize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(UnrulyDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.count { $0 != .empty }, new.marks.count { $0 != .empty })
            }
    }

    private func caption(_ state: UnrulyState, _ analysis: UnrulyAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + (analysis.isSolved ? "completo" : analysis.freeCount == 1 ? "falta 1 casa" : "faltam \(analysis.freeCount) casas")
    }
}
