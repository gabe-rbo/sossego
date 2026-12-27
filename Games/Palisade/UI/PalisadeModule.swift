import ChimeKit
import PalisadeRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum PalisadeModule: GameModule {
    public static let info = GameInfo(
        id: "palisade",
        title: "Cercas",
        tagline: "Divida o terreno em partes do mesmo tamanho.",
        family: .logic,
        rules: [
            "Divida o tabuleiro em **regiões do mesmo tamanho**. No 5 × 5 cada uma tem 5 casas, no 7 × 7 tem 7 e no 9 × 9 tem 9.",
            "O número diz **quantos dos quatro lados** da casa têm cerca. A borda do tabuleiro também conta.",
            "Toda cerca separa duas regiões diferentes: nenhuma fica solta no meio de uma região.",
        ],
        controls: [
            "Clique entre duas casas para pôr ou tirar uma cerca. Arraste pelos cantos para desenhar várias; "
                + "se a primeira já tem cerca, o arrasto apaga.",
            "Com o botão direito, clique ou arraste para anotar que duas casas ficam **juntas**. É só uma anotação.",
            "No teclado, as setas andam pelos cantos. **W**, **A**, **S** e **D** põem ou tiram a cerca que sai "
                + "do canto para cima, esquerda, baixo e direita; com **Shift**, a anotação.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { PalisadeScreen(store: store) }
    public static func makeArtwork() -> some View { PalisadeArtwork() }
}

private struct PalisadeScreen: View {
    @State private var session: GameSession<PalisadeRules>
    @State private var hints: HintAssistant<PalisadeRules, PalisadeHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<PalisadeRules>(game: PalisadeModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: PalisadeRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { PalisadeAnalysis(of: $0) }

        GameScaffold(
            PalisadeModule.info, session: session,
            caption: { state in caption(analysis ?? PalisadeAnalysis(of: state), state.board) },
            result: { _, _ in
                GameResult("Terreno dividido", "Todas as partes têm o mesmo tamanho, e os números conferem.")
            },
            board: { state in
                PalisadeBoardView(
                    state: state, analysis: analysis ?? PalisadeAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(PalisadeSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(PalisadeDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.count { $0 == .fence }, new.marks.count { $0 == .fence })
            }
    }

    private func caption(_ analysis: PalisadeAnalysis, _ board: PalisadeBoard) -> String {
        let total = board.size.count / board.regionSize
        let rest = analysis.isSolved ? "completo" : "\(analysis.finishedAreas.count) de \(total) regiões"
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
