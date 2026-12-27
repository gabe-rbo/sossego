import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import UntangleRules

public enum UntangleModule: GameModule {
    public static let info = GameInfo(
        id: "untangle",
        title: "Desembaraçar",
        tagline: "Arraste os pontos até que nenhuma ligação cruze outra.",
        family: .logic,
        rules: [
            "Cada ponto está ligado a alguns outros. As ligações são sempre retas e acompanham os pontos.",
            "Vence quem deixa o desenho **sem nenhum cruzamento**. Qualquer desenho assim vale.",
            "Uma ligação também está embaraçada se passa **por baixo de um ponto** que não é dela. Dois pontos ligados também não podem ficar encostados.",
            "Um anel vermelho marca os pontos nessas duas situações.",
            "Ligações livres ficam verdes e mais grossas.",
            "Sempre há resposta: o grafo nasce de um desenho sem cruzamentos.",
        ],
        controls: [
            "Arraste um ponto para outro lugar. Enquanto ele se move, as ligações dele ficam azuis.",
            "No teclado, as setas escolhem um ponto, e **N** passa por todos, um a um. **Espaço** pega o ponto, as setas o levam e **Espaço** solta. Com **Shift**, o passo é menor.",
            "**Esc** devolve o ponto que está no ar.",
            "**Dica** (tecla **H**) mostra um ponto e um bom lugar para ele. Peça outra vez para aplicá-la.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { UntangleScreen(store: store) }
    public static func makeArtwork() -> some View { UntangleArtwork() }
}

private struct UntangleScreen: View {
    @State private var session: GameSession<UntangleRules>
    @State private var hints: HintAssistant<UntangleRules, UntangleHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<UntangleRules>(game: UntangleModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: UntangleRules.hint))
    }

    var body: some View {
        GameScaffold(
            UntangleModule.info, session: session,
            caption: caption,
            result: { _, _ in GameResult("Desembaraçado", "Nenhuma ligação cruza outra.") },
            board: { state in
                UntangleBoardView(state: state, hint: hints.hint, session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(UntangleSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(UntangleDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { _, _ in .slide }
    }

    private func caption(_ state: UntangleState) -> String {
        let count = state.tangles.count
        let rest = switch count {
        case 0: "Sem cruzamentos"
        case 1: "1 cruzamento"
        default: "\(count) cruzamentos"
        }
        // O que muda vem antes: em janelas estreitas o fim do subtítulo é cortado.
        let options = session.options
        return "\(rest) · \(options.size.title), \(options.difficulty.title.lowercased())"
    }
}
