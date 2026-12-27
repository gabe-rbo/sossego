import ChimeKit
import PearlRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum PearlModule: GameModule {
    public static let info = GameInfo(
        id: "pearl",
        title: "Pérolas",
        tagline: "Passe um único fio por todas as pérolas.",
        family: .logic,
        rules: [
            "Ligue casas vizinhas com linhas. No fim há **um só laço fechado**, sem cruzamentos e sem pontas soltas.",
            "O laço passa por **todas as pérolas**. As outras casas podem ficar de fora.",
            "Na pérola **branca** ele passa reto, e vira na casa de antes ou na de depois, ou nas duas.",
            "Na pérola **preta** ele vira, e segue reto pela casa de antes e pela de depois.",
        ],
        controls: [
            "Arraste de casa em casa para desenhar. Se o primeiro traço já tem linha, o arrasto apaga. "
                + "Voltar pelo mesmo traço desfaz o último passo.",
            "Clique entre duas casas para pôr ou tirar uma linha.",
            "Com o botão direito, clique ou arraste para pôr ou tirar um **×**, que só serve de anotação.",
            "No teclado, as setas andam pelas casas. **W**, **A**, **S** e **D** põem ou tiram a linha que sai "
                + "da casa para cima, esquerda, baixo e direita; com **Shift**, o ×.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { PearlScreen(store: store) }
    public static func makeArtwork() -> some View { PearlArtwork() }
}

private struct PearlScreen: View {
    @State private var session: GameSession<PearlRules>
    @State private var hints: HintAssistant<PearlRules, PearlHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<PearlRules>(game: PearlModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: PearlRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { PearlAnalysis(of: $0) }

        GameScaffold(
            PearlModule.info, session: session,
            caption: { state in caption(analysis ?? PearlAnalysis(of: state)) },
            result: { _, _ in
                GameResult("Colar pronto", "Um único fio passa por todas as pérolas.")
            },
            board: { state in
                PearlBoardView(
                    state: state, analysis: analysis ?? PearlAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(PearlSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(PearlDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.count { $0 == .line }, new.marks.count { $0 == .line })
            }
    }

    private func caption(_ analysis: PearlAnalysis) -> String {
        let missing = analysis.pearls.values.count { $0 != .satisfied }
        let rest = switch missing {
        case 0: analysis.isSolved ? "laço fechado" : "falta fechar o laço"
        case 1: "falta 1 pérola"
        default: "faltam \(missing) pérolas"
        }
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
