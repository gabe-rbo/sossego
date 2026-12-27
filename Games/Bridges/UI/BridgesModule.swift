import BridgesRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum BridgesModule: GameModule {
    public static let info = GameInfo(
        id: "bridges",
        title: "Pontes",
        tagline: "Ligue todas as ilhas em um só arquipélago.",
        family: .logic,
        rules: [
            "Cada número diz exatamente **quantas pontes** chegam à ilha.",
            "As pontes vão em linha reta, na horizontal ou na vertical, até a próxima ilha.",
            "Entre duas ilhas cabem **até duas** pontes.",
            "Pontes **não se cruzam** nem passam por cima de ilhas.",
            "No fim, dá para ir de qualquer ilha a qualquer outra.",
        ],
        controls: [
            "Arraste de uma ilha na direção de outra, ou clique na água entre as duas: nenhuma ponte, "
                + "uma, duas e nenhuma de novo.",
            "Com o botão direito, arraste ou clique para pôr ou tirar um **×**, que só serve de anotação.",
            "Onde duas ligações se cruzam, o clique vale para a que já tem ponte ou para a mais próxima.",
            "No teclado, use as setas. Sobre uma ilha, **W**, **A**, **S** e **D** mudam a ligação para cima, "
                + "esquerda, baixo e direita; com **Shift**, põem ou tiram o ×.",
            "Sobre a água, **Espaço** muda a ligação que passa por ali; com **Shift**, põe ou tira o ×.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { BridgesScreen(store: store) }
    public static func makeArtwork() -> some View { BridgesArtwork() }
}

private struct BridgesScreen: View {
    @State private var session: GameSession<BridgesRules>
    @State private var hints: HintAssistant<BridgesRules, BridgesHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<BridgesRules>(game: BridgesModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: BridgesRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { BridgesAnalysis(of: $0) }

        GameScaffold(
            BridgesModule.info, session: session,
            caption: { state in caption(analysis ?? BridgesAnalysis(of: state)) },
            result: { _, _ in
                GameResult("Arquipélago ligado", "Todas as ilhas estão ligadas e todos os números conferem.")
            },
            board: { state in
                BridgesBoardView(
                    state: state, analysis: analysis ?? BridgesAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(BridgesSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(BridgesDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.reduce(0) { $0 + $1.bridges }, new.marks.reduce(0) { $0 + $1.bridges })
            }
    }

    private func caption(_ analysis: BridgesAnalysis) -> String {
        let missing = analysis.islands.values.count { $0 != .satisfied }
        let rest = switch missing {
        case 0: analysis.isolated.isEmpty ? "ilhas completas" : "grupos separados"
        case 1: "falta 1 ilha"
        default: "faltam \(missing) ilhas"
        }
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
