import ChimeKit
import FillingRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum FillingModule: GameModule {
    public static let info = GameInfo(
        id: "filling",
        title: "Regiões numeradas",
        tagline: "Cada número diz o tamanho da sua região.",
        family: .logic,
        rules: [
            "Escreva um número de **1 a 9** em cada casa.",
            "Números iguais que se encostam pelos lados formam uma **região**.",
            "Cada região tem **tantas casas quanto o seu número**: a do 4 tem quatro casas, e o 1 fica sozinho.",
            "Uma região pode não ter nenhum número impresso. Ela só aparece quando você a escreve.",
        ],
        controls: [
            "Arraste a partir de um número para estendê-lo pelas casas vizinhas. Voltar pelo mesmo caminho desfaz o último passo.",
            "Clique em uma casa e depois no número, ou digite o número. Arraste por casas vazias para escolher várias de uma vez.",
            "O botão direito apaga. **Apagar** (tecla **Delete**) limpa as casas escolhidas.",
            "No teclado, use as setas e os números.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { FillingScreen(store: store) }
    public static func makeArtwork() -> some View { FillingArtwork() }
}

private struct FillingScreen: View {
    @State private var session: GameSession<FillingRules>
    @State private var hints: HintAssistant<FillingRules, FillingHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<FillingRules>(game: FillingModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: FillingRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { FillingAnalysis(of: $0) }

        GameScaffold(
            FillingModule.info, session: session,
            caption: { state in caption(analysis ?? FillingAnalysis(of: state)) },
            result: { _, _ in GameResult("Tudo dividido", "Cada região tem tantas casas quanto o seu número.") },
            board: { state in
                FillingBoardView(
                    state: state, analysis: analysis ?? FillingAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(FillingSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(FillingDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.values.count { $0 != 0 }, new.values.count { $0 != 0 })
            }
    }

    private func caption(_ analysis: FillingAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + (analysis.isSolved ? "completo" : analysis.freeCount == 0 ? "há algo errado"
                : analysis.freeCount == 1 ? "falta 1 casa" : "faltam \(analysis.freeCount) casas")
    }
}
