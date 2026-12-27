import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import TracksRules

public enum TracksModule: GameModule {
    public static let info = GameInfo(
        id: "tracks",
        title: "Trilhos",
        tagline: "Uma linha de trem só, da entrada à saída.",
        family: .logic,
        rules: [
            "Construa **uma linha só**, que entra pela esquerda e sai por cima.",
            "A linha **não se cruza**, não se divide e não deixa trilho de fora.",
            "O número de cada linha e de cada coluna diz **quantas casas** dela têm trilho.",
            "Os trechos de fundo escuro já vêm prontos e não mudam.",
        ],
        controls: [
            "Arraste de casa em casa para construir. Se o primeiro trecho já tem trilho, o arrasto apaga. "
                + "Voltar pelo mesmo caminho desfaz o último passo.",
            "Clique perto do lado de uma casa para pôr ou tirar o trilho que passa por ali.",
            "Clique com o botão direito no meio de uma casa para anotar com **×** que ela fica vazia, ou perto do lado para "
                + "fechar só aquela passagem. Arraste com o botão direito para anotar várias casas.",
            "Clique no meio de uma casa para anotar com um **ponto** que algum trilho passa por ela.",
            "Clique no número de uma fileira completa para pôr × no resto dela.",
            "No teclado, use as setas. **W**, **A**, **S** e **D** põem ou tiram o trilho para cima, esquerda, baixo e direita; "
                + "com **Shift**, o ×. **X** anota a casa vazia e **Espaço**, o ponto.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { TracksScreen(store: store) }
    public static func makeArtwork() -> some View { TracksArtwork() }
}

private struct TracksScreen: View {
    @State private var session: GameSession<TracksRules>
    @State private var hints: HintAssistant<TracksRules, TracksHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<TracksRules>(game: TracksModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: TracksRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { TracksAnalysis(of: $0) }

        GameScaffold(
            TracksModule.info, session: session,
            caption: { state in caption(state, analysis ?? TracksAnalysis(of: state)) },
            result: { _, _ in GameResult("Linha pronta", "O trem vai da entrada à saída, e todos os números conferem.") },
            board: { state in
                TracksBoardView(
                    state: state, analysis: analysis ?? TracksAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(TracksSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(TracksDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.count { $0 == .track }, new.marks.count { $0 == .track })
            }
    }

    private func caption(_ state: TracksState, _ analysis: TracksAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + "\(analysis.trackCount) de \(state.board.rowClues.reduce(0, +)) trilhos"
    }
}
