import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import TentsRules

public enum TentsModule: GameModule {
    public static let info = GameInfo(
        id: "tents",
        title: "Barracas",
        tagline: "Uma barraca para cada árvore, sem vizinhos colados.",
        family: .logic,
        rules: [
            "Cada árvore tem **uma barraca só dela**, em uma casa ao lado: acima, abaixo, à esquerda ou à direita.",
            "Duas barracas **nunca se tocam**, nem pelas pontas.",
            "O número de cada linha e de cada coluna diz **quantas barracas** há nela.",
            "Uma barraca pode ficar ao lado de duas árvores, desde que cada árvore tenha a sua.",
        ],
        controls: [
            "Clique em uma casa para alternar entre vazia, barraca e **grama**, que anota que ali não há barraca.",
            "Clique com o botão direito para pôr ou tirar a grama. Arraste para marcar várias casas de uma vez.",
            "Clique no número de uma fileira que já tem todas as barracas para pôr grama no resto dela.",
            "No teclado, use as setas, **Espaço** para alternar e **X** para a grama.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { TentsScreen(store: store) }
    public static func makeArtwork() -> some View { TentsArtwork() }
}

private struct TentsScreen: View {
    @State private var session: GameSession<TentsRules>
    @State private var hints: HintAssistant<TentsRules, TentsHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<TentsRules>(game: TentsModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: TentsRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { TentsAnalysis(of: $0) }

        GameScaffold(
            TentsModule.info, session: session,
            caption: { state in caption(state, analysis ?? TentsAnalysis(of: state)) },
            result: { _, _ in GameResult("Acampamento montado", "Cada árvore tem a sua barraca, e nenhuma encosta na outra.") },
            board: { state in
                TentsBoardView(
                    state: state, analysis: analysis ?? TentsAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(TentsSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(TentsDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.count { $0 == .tent }, new.marks.count { $0 == .tent })
            }
    }

    private func caption(_ state: TentsState, _ analysis: TentsAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + "\(analysis.tentCount) de \(state.board.trees.count { $0 }) barracas"
    }
}
