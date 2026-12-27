import CampoMinadoRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum CampoMinadoModule: GameModule {
    public static let info = GameInfo(
        id: "campo-minado",
        title: "Campo Minado",
        tagline: "Abra o campo inteiro sem pisar em uma mina. Sem chutes.",
        family: .logic,
        rules: [
            "Abra **todas as casas sem mina**. Abrir uma mina encerra a partida.",
            "Cada número diz quantas minas há nas **oito casas** em volta.",
            "O jogo começa com uma região já aberta, e todo campo se resolve **sem chutar**.",
            "O nível diz o raciocínio mais difícil que o campo pede.",
            "Abrir uma casa não se desfaz. Bandeiras, sim.",
        ],
        controls: [
            "**Clique** abre a casa. **Clique com o botão direito** (ou dois dedos) põe ou tira a bandeira.",
            "Clicar em um número com bandeiras suficientes em volta abre as outras vizinhas.",
            "No teclado, use as setas, **Espaço** para abrir e **F** para a bandeira.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para fazê-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { CampoMinadoScreen(store: store) }
    public static func makeArtwork() -> some View { CampoMinadoArtwork() }
}

private struct CampoMinadoScreen: View {
    @State private var session: GameSession<CampoMinadoRules>
    @State private var hints: HintAssistant<CampoMinadoRules, MineHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<CampoMinadoRules>(game: CampoMinadoModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: CampoMinadoRules.hint))
    }

    var body: some View {
        GameScaffold(
            CampoMinadoModule.info, session: session,
            caption: caption,
            result: { _, outcome in
                outcome == .lost
                    ? GameResult("Você pisou em uma mina", "Dava para evitar: nenhum campo exige chute.", symbol: "burst.fill")
                    : GameResult("Campo limpo", "Todas as casas seguras estão abertas.", symbol: "flag.checkered")
            },
            board: { state in
                MineBoardView(state: state, hint: hints.hint, session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(MineSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(MineDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                // Abrir uma área inteira de uma vez soa diferente de abrir uma casa.
                let count = new.opened.count { $0 } - old.opened.count { $0 }
                return switch count {
                case 0: .tally(old.flagCount, new.flagCount)
                case 1...8: .place
                default: .complete(step: 2)
                }
            }
    }

    private func caption(_ state: MineState) -> String {
        let options = session.options
        let left = state.mineCount - state.flagCount
        let rest = state.isCleared ? "campo limpo" : left == 1 ? "1 mina sem bandeira" : "\(left) minas sem bandeira"
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
