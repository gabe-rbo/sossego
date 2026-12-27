import ChimeKit
import PegsRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum PegsModule: GameModule {
    public static let info = GameInfo(
        id: "pegs",
        title: "Resta um",
        tagline: "Salte sobre os pinos até sobrar um só.",
        family: .logic,
        rules: [
            "Um pino **salta sobre o vizinho** e cai no furo vazio logo depois dele. O pino pulado sai do tabuleiro.",
            "Os saltos vão para cima, para baixo e para os lados, nunca na diagonal.",
            "Vence quem deixa **um pino só**, em qualquer furo. Na Cruz, terminar no furo que começou vazio é ainda mais bonito.",
            "Todo começo tem solução. Se os saltos acabarem antes, desfaça e tente outro caminho.",
        ],
        controls: [
            "Arraste um pino até o furo. Ou clique nele e depois em um dos furos marcados.",
            "Depois de um salto, o mesmo pino continua escolhido se ainda puder saltar.",
            "No teclado, as setas movem o cursor, e **Espaço** escolhe o pino e depois o furo. **Esc** larga o pino.",
            "**Dica** (tecla **H**) mostra um salto que ainda leva a um pino só. Se não houver mais nenhum, ela diz até onde voltar. Peça outra vez para aplicá-la.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { PegsScreen(store: store) }
    public static func makeArtwork() -> some View { PegsArtwork() }
}

private struct PegsScreen: View {
    @State private var session: GameSession<PegsRules>
    @State private var hints: HintAssistant<PegsRules, PegsHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<PegsRules>(game: PegsModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: PegsRules.hint))
    }

    var body: some View {
        GameScaffold(
            PegsModule.info, session: session,
            caption: { state in "\(session.options.shape.title) · " + quantity(state.count, "pino", "pinos") },
            result: result,
            board: { state in
                PegsBoardView(state: state, hint: hints.hint, session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tabuleiro", selection: options.shape) {
                    ForEach(PegsShape.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if !options.wrappedValue.shape.isDrawn {
                    Picker("Furo vazio", selection: options.opening) {
                        ForEach(PegsOptions.Opening.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in new.count < old.count ? .capture : .slide }
    }

    private func result(_ state: PegsState, _ outcome: GameOutcome) -> GameResult {
        guard outcome == .solved else {
            return GameResult("Acabaram os saltos", "Restaram \(state.count) pinos. Desfaça para tentar outro caminho.", symbol: "arrow.uturn.backward")
        }
        // Só nos tabuleiros que começam com um furo vazio.
        let returned = state.board.full & ~state.start == state.pegs
        return GameResult("Resta um", returned ? "E no furo que começou vazio: o final mais bonito." : "Sobrou um pino só.")
    }
}
