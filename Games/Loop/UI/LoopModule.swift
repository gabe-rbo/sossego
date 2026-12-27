import ChimeKit
import LoopRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum LoopModule: GameModule {
    public static let info = GameInfo(
        id: "loop",
        title: "Laço",
        tagline: "Trace um único laço em volta dos números.",
        family: .logic,
        rules: [
            "Ligue cantos vizinhos com linhas.",
            "No fim há **um só laço fechado**, sem cruzamentos e sem pontas soltas.",
            "O número diz quantos dos **quatro lados** da casa fazem parte do laço.",
            "Casas sem número aceitam qualquer quantidade.",
        ],
        controls: [
            "Clique em um traço para pôr ou tirar a linha.",
            "Com o botão direito, clique para pôr ou tirar um **×**, que só serve de anotação.",
            "Arraste de canto em canto para desenhar várias linhas de uma vez. Se o primeiro traço já tem linha, "
                + "o arrasto apaga. Voltar pelo mesmo traço desfaz o último passo.",
            "Arraste com o botão direito para marcar ou apagar vários **×**.",
            "No teclado, as setas andam pelos cantos. **W**, **A**, **S** e **D** põem ou tiram a linha que sai "
                + "do canto para cima, esquerda, baixo e direita; com **Shift**, o ×.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { LoopScreen(store: store) }
    public static func makeArtwork() -> some View { LoopArtwork() }
}

private struct LoopScreen: View {
    @State private var session: GameSession<LoopRules>
    @State private var hints: HintAssistant<LoopRules, LoopHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<LoopRules>(game: LoopModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: LoopRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { LoopAnalysis(of: $0) }

        GameScaffold(
            LoopModule.info, session: session,
            caption: { state in caption(analysis ?? LoopAnalysis(of: state)) },
            result: { _, _ in
                GameResult("Laço fechado", "Um único laço, e todos os números conferem.")
            },
            board: { state in
                LoopBoardView(
                    state: state, analysis: analysis ?? LoopAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(LoopSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(LoopDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.count { $0 == .line }, new.marks.count { $0 == .line })
            }
    }

    private func caption(_ analysis: LoopAnalysis) -> String {
        let missing = analysis.clues.values.count { $0 != .satisfied }
        let rest = switch missing {
        case 0: analysis.isSolved ? "laço fechado" : "falta fechar o laço"
        case 1: "falta 1 número"
        default: "faltam \(missing) números"
        }
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
