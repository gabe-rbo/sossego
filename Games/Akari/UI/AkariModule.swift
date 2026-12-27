import AkariRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum AkariModule: GameModule {
    public static let info = GameInfo(
        id: "akari",
        title: "Akari",
        tagline: "Acenda lâmpadas até não sobrar nenhuma casa no escuro.",
        family: .logic,
        rules: [
            "Coloque lâmpadas nas casas brancas até **iluminar todas** elas.",
            "Uma lâmpada ilumina a própria casa e segue em linha reta, para os quatro lados, até uma casa preta ou a borda.",
            "Uma lâmpada **não pode iluminar outra**.",
            "O número em uma casa preta diz exatamente quantas lâmpadas encostam nela pelos lados.",
            "Casas pretas sem número aceitam qualquer quantidade.",
        ],
        controls: [
            "Clique em uma casa branca para alternar entre vazia, lâmpada e **×**.",
            "Clique com o botão direito para pôr ou tirar o **×**, que só serve de anotação.",
            "Arraste para marcar várias casas vazias com **×** de uma vez.",
            "No teclado, use as setas, **Espaço** para alternar e **X** para o ×.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { AkariScreen(store: store) }
    public static func makeArtwork() -> some View { AkariArtwork() }
}

private struct AkariScreen: View {
    @State private var session: GameSession<AkariRules>
    @State private var hints: HintAssistant<AkariRules, AkariHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<AkariRules>(game: AkariModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: AkariRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { AkariAnalysis(of: $0) }

        GameScaffold(
            AkariModule.info, session: session,
            caption: { state in caption(state, analysis ?? AkariAnalysis(of: state)) },
            result: { _, _ in
                GameResult("Tudo iluminado", "Nenhuma casa ficou no escuro.", symbol: "lightbulb.max.fill")
            },
            board: { state in
                AkariBoardView(
                    state: state, analysis: analysis ?? AkariAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(AkariSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(AkariDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in .tally(old.lamps.count, new.lamps.count) }
    }

    private func caption(_ state: AkariState, _ analysis: AkariAnalysis) -> String {
        let dark = state.board.cells.count { $0 == .white } - analysis.lit.count
        let rest = switch dark {
        case 0: "tudo iluminado"
        case 1: "1 casa escura"
        default: "\(dark) casas escuras"
        }
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
