import ChimeKit
import MagnetsRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum MagnetsModule: GameModule {
    public static let info = GameInfo(
        id: "magnets",
        title: "Ímãs",
        tagline: "Ímãs e peças neutras, sem polos iguais encostados.",
        family: .logic,
        rules: [
            "Cada peça ocupa duas casas e é um **ímã**, com um polo **+** e um polo **−**, ou é **neutra**.",
            "Polos iguais **nunca se encostam** pelos lados. Polos diferentes podem.",
            "Os números de cada linha e coluna dizem **quantos polos** há nela: os vermelhos contam os **+**, os azuis contam os **−**.",
            "Do nível médio em diante, algumas contas ficam escondidas.",
        ],
        controls: [
            "Clique em uma casa para alternar: + nela, − nela, neutra e vazia. A outra metade da peça acompanha.",
            "Clique com o botão direito para marcar a peça como neutra, depois como **ímã sem lado definido** e depois vazia.",
            "Arraste para marcar várias peças neutras de uma vez. Peças vazias também valem como neutras no fim.",
            "Clique no número de uma fileira com as duas contas completas para marcar o resto dela como neutro.",
            "No teclado, use as setas, **Espaço** para alternar, **+**, **−**, **X** para neutra e **M** para ímã sem lado definido.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { MagnetsScreen(store: store) }
    public static func makeArtwork() -> some View { MagnetsArtwork() }
}

private struct MagnetsScreen: View {
    @State private var session: GameSession<MagnetsRules>
    @State private var hints: HintAssistant<MagnetsRules, MagnetsHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<MagnetsRules>(game: MagnetsModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: MagnetsRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { MagnetsAnalysis(of: $0) }

        GameScaffold(
            MagnetsModule.info, session: session,
            caption: { state in caption(analysis ?? MagnetsAnalysis(of: state)) },
            result: { _, _ in GameResult("Tudo no lugar", "As contas batem, e nenhum polo encosta em um igual.") },
            board: { state in
                MagnetsBoardView(
                    state: state, analysis: analysis ?? MagnetsAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(MagnetsSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(MagnetsDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.count { $0.isDecided }, new.marks.count { $0.isDecided })
            }
    }

    private func caption(_ analysis: MagnetsAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + (analysis.isSolved ? "completo" : analysis.magnetCount == 1 ? "1 ímã posto" : "\(analysis.magnetCount) ímãs postos")
    }
}
