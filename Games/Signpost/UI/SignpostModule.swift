import ChimeKit
import SignpostRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum SignpostModule: GameModule {
    public static let info = GameInfo(
        id: "signpost",
        title: "Setas em Sequência",
        tagline: "Siga as setas e numere todas as casas.",
        family: .logic,
        rules: [
            "Ligue todas as casas em **uma fila só**, do 1 ao último número.",
            "Cada seta aponta para a **casa seguinte**, que pode estar a qualquer distância naquela direção.",
            "Os números em negrito já vêm no lugar certo. A casa com a **estrela** é a última.",
            "Todo tabuleiro tem **uma única solução** e se resolve sem chutar.",
        ],
        controls: [
            "Arraste de uma casa até a seguinte para ligar as duas. Também dá para clicar em uma e depois na outra: "
                + "as casas possíveis ficam marcadas.",
            "Clique com o botão direito em uma casa para soltá-la das vizinhas na fila.",
            "Trechos ligados que ainda não têm número aparecem como **a**, **a+1**, **a+2**.",
            "A bolinha diz que ainda falta saber quem vem **antes** da casa. A seta fica clara quando já tem destino.",
            "No teclado, use as setas e **Espaço** para escolher as casas, **Apagar** para soltar e **Esc** para desistir.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { SignpostScreen(store: store) }
    public static func makeArtwork() -> some View { SignpostArtwork() }
}

private struct SignpostScreen: View {
    @State private var session: GameSession<SignpostRules>
    @State private var hints: HintAssistant<SignpostRules, SignpostHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<SignpostRules>(game: SignpostModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: SignpostRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { SignpostAnalysis(of: $0) }

        GameScaffold(
            SignpostModule.info, session: session,
            caption: { state in caption(state, analysis ?? SignpostAnalysis(of: state)) },
            result: { state, _ in GameResult("Fila completa", "Do 1 ao \(state.board.count), cada seta aponta para a casa seguinte.") },
            board: { state in
                SignpostBoardView(
                    state: state, analysis: analysis ?? SignpostAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(SignpostSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(SignpostDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.next.count { $0 != nil }, new.next.count { $0 != nil })
            }
    }

    private func caption(_ state: SignpostState, _ analysis: SignpostAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + "\(analysis.linkCount) de \(state.board.count - 1) ligações"
    }
}
