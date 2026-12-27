import ChimeKit
import GalaxiesRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum GalaxiesModule: GameModule {
    public static let info = GameInfo(
        id: "galaxies",
        title: "Galáxias",
        tagline: "Dê a cada ponto uma região que fique igual depois de meia-volta.",
        family: .logic,
        rules: [
            "Divida o tabuleiro inteiro em **galáxias**, uma em volta de cada ponto.",
            "O ponto é o **centro** da galáxia: girada meia-volta em torno dele, ela fica igual. "
                + "Por isso, cada casa tem um par do outro lado do ponto.",
            "Cada galáxia é **um só pedaço**, ligado pelos lados das casas, e tem um único ponto.",
            "As casas que tocam um ponto já são dele desde o começo.",
        ],
        controls: [
            "**Arraste** a partir de uma galáxia para aumentá-la. A casa do outro lado do ponto entra junto.",
            "**Clique** em uma casa vazia para dá-la à última galáxia usada, ou à mais próxima que caiba.",
            "Clique em uma casa ocupada para soltá-la. Com o botão direito, arraste para soltar várias.",
            "No teclado, use as setas. **Espaço** sobre uma galáxia a escolhe; sobre uma casa vazia, dá a casa a ela.",
            "**Delete** (apagar) solta a casa.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { GalaxiesScreen(store: store) }
    public static func makeArtwork() -> some View { GalaxiesArtwork() }
}

private struct GalaxiesScreen: View {
    @State private var session: GameSession<GalaxiesRules>
    @State private var hints: HintAssistant<GalaxiesRules, GalaxiesHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<GalaxiesRules>(game: GalaxiesModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: GalaxiesRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { GalaxiesAnalysis(of: $0) }

        GameScaffold(
            GalaxiesModule.info, session: session,
            caption: { state in caption(analysis ?? GalaxiesAnalysis(of: state)) },
            result: { _, _ in
                GameResult("Céu completo", "Cada galáxia fica igual depois de meia-volta em torno do seu ponto.")
            },
            board: { state in
                GalaxiesBoardView(
                    state: state, analysis: analysis ?? GalaxiesAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(GalaxiesSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(GalaxiesDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.owners.count { $0 != nil }, new.owners.count { $0 != nil })
            }
    }

    private func caption(_ analysis: GalaxiesAnalysis) -> String {
        let rest = switch analysis.emptyCount {
        case 0: analysis.isSolved ? "completo" : "há galáxias partidas"
        case 1: "falta 1 casa"
        default: "faltam \(analysis.emptyCount) casas"
        }
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
