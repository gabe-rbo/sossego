import ChimeKit
import SlantRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum SlantModule: GameModule {
    public static let info = GameInfo(
        id: "slant",
        title: "Diagonais",
        tagline: "Trace uma diagonal em cada casa sem fechar nenhum laço.",
        family: .logic,
        rules: [
            "Trace em **cada casa** uma diagonal: descendente (`\\`) ou ascendente (`/`).",
            "O número em um cruzamento diz exatamente **quantas diagonais tocam** aquele ponto.",
            "Cruzamentos sem número aceitam qualquer quantidade.",
            "As diagonais **nunca podem formar um laço** fechado.",
        ],
        controls: [
            "Clique em uma casa para alternar entre vazia, `\\` e `/`.",
            "Clique com o botão direito para alternar no sentido contrário: vazia, `/` e `\\`.",
            "No teclado, use as setas e **Espaço** para alternar.",
            "As teclas `\\` ou **Z** traçam a descendente; `/` ou **X**, a ascendente. Repetir a mesma tecla apaga.",
            "**Delete** (apagar) limpa a casa.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { SlantScreen(store: store) }
    public static func makeArtwork() -> some View { SlantArtwork() }
}

private struct SlantScreen: View {
    @State private var session: GameSession<SlantRules>
    @State private var hints: HintAssistant<SlantRules, SlantHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<SlantRules>(game: SlantModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: SlantRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { SlantAnalysis(of: $0) }

        GameScaffold(
            SlantModule.info, session: session,
            caption: { state in caption(analysis ?? SlantAnalysis(of: state)) },
            result: { _, _ in
                GameResult("Diagonais completas", "Todos os números conferem e não há nenhum laço.")
            },
            board: { state in
                SlantBoardView(
                    state: state, analysis: analysis ?? SlantAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(SlantSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(SlantDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.slopes.count { $0 != nil }, new.slopes.count { $0 != nil })
            }
    }

    private func caption(_ analysis: SlantAnalysis) -> String {
        let rest = switch analysis.emptyCount {
        case 0: "nenhuma casa vazia"
        case 1: "1 casa vazia"
        default: "\(analysis.emptyCount) casas vazias"
        }
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
