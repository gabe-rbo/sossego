import ChimeKit
import DominosaRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum DominosaModule: GameModule {
    public static let info = GameInfo(
        id: "dominosa",
        title: "Dominó escondido",
        tagline: "Ache onde está cada peça do jogo completo.",
        family: .logic,
        rules: [
            "Os números são as metades de um jogo de dominós completo. Cubra o tabuleiro com ele.",
            "Um dominó cobre **duas casas vizinhas**, deitado ou em pé.",
            "Cada dominó aparece **uma vez só**: há um 0-0, um 0-1, um 0-2 e assim por diante.",
        ],
        controls: [
            "Clique entre duas casas, ou arraste de uma para a outra, para pôr ou tirar um dominó.",
            "Com o botão direito, clique entre duas casas para anotar com **×** que ali não há dominó.",
            "Clique no meio de uma casa, ou digite um **número**, para realçar todos os iguais. Dá para realçar dois números por vez.",
            "No teclado, use as setas. **W**, **A**, **S** e **D** põem ou tiram um dominó para cima, esquerda, baixo e direita; "
                + "com **Shift**, o ×. **Espaço** realça o número.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { DominosaScreen(store: store) }
    public static func makeArtwork() -> some View { DominosaArtwork() }
}

private struct DominosaScreen: View {
    @State private var session: GameSession<DominosaRules>
    @State private var hints: HintAssistant<DominosaRules, DominosaHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<DominosaRules>(game: DominosaModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: DominosaRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { DominosaAnalysis(of: $0) }

        GameScaffold(
            DominosaModule.info, session: session,
            caption: { state in caption(state, analysis ?? DominosaAnalysis(of: state)) },
            result: { _, _ in GameResult("Jogo completo", "Todos os dominós no lugar, e nenhum repetido.") },
            board: { state in
                DominosaBoardView(
                    state: state, analysis: analysis ?? DominosaAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Números", selection: options.size) {
                    ForEach(DominosaSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(DominosaDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.count { $0 == .domino }, new.marks.count { $0 == .domino })
            }
    }

    private func caption(_ state: DominosaState, _ analysis: DominosaAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + "\(analysis.dominoCount) de \(state.board.pairs.count) dominós"
    }
}
