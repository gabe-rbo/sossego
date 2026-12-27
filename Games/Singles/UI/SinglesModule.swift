import ChimeKit
import SinglesRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum SinglesModule: GameModule {
    public static let info = GameInfo(
        id: "singles",
        title: "Repetidos",
        tagline: "Risque números até nenhum se repetir na fileira.",
        family: .logic,
        rules: [
            "Risque casas até que **nenhum número se repita** em uma linha ou coluna.",
            "Duas casas riscadas **nunca se encostam** pelos lados. Pelas pontas, podem.",
            "As casas que ficam formam **um grupo só**, ligado pelos lados.",
        ],
        controls: [
            "Clique em uma casa para alternar entre livre, **riscada** e **marcada para ficar**, com um círculo.",
            "Clique com o botão direito para pôr ou tirar o círculo. Arraste para marcar várias casas de uma vez.",
            "O círculo é só uma anotação: para vencer, basta riscar as casas certas.",
            "No teclado, use as setas, **Espaço** para alternar e **X** para o círculo.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { SinglesScreen(store: store) }
    public static func makeArtwork() -> some View { SinglesArtwork() }
}

private struct SinglesScreen: View {
    @State private var session: GameSession<SinglesRules>
    @State private var hints: HintAssistant<SinglesRules, SinglesHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<SinglesRules>(game: SinglesModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: SinglesRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { SinglesAnalysis(of: $0) }

        GameScaffold(
            SinglesModule.info, session: session,
            caption: { state in caption(analysis ?? SinglesAnalysis(of: state)) },
            result: { _, _ in GameResult("Sem repetição", "Nenhum número se repete, e as casas que ficaram estão todas ligadas.") },
            board: { state in
                SinglesBoardView(
                    state: state, analysis: analysis ?? SinglesAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(SinglesSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(SinglesDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.count { $0 == .shaded }, new.marks.count { $0 == .shaded })
            }
    }

    private func caption(_ analysis: SinglesAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + (analysis.isSolved ? "completo" : analysis.repeatedCount == 0 ? "há algo errado"
                : "\(analysis.repeatedCount) repetidas")
    }
}
