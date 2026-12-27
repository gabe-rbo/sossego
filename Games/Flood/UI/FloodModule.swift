import ChimeKit
import FloodRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum FloodModule: GameModule {
    public static let info = GameInfo(
        id: "flood",
        title: "Maré de cores",
        tagline: "Espalhe uma cor só pela grade toda, em poucas jogadas.",
        family: .logic,
        rules: [
            "Sua área começa no **canto de cima, à esquerda**, e tem um contorno.",
            "A cada jogada, escolha uma cor. A área inteira **muda para essa cor** e se junta às casas vizinhas que já eram dela.",
            "Só dá para escolher uma cor que encoste na sua área.",
            "Vence quem deixa a grade com **uma cor só** antes de as jogadas acabarem. Sempre há um jeito.",
        ],
        controls: [
            "Clique em um botão de cor, ou em qualquer casa da cor que você quer.",
            "No teclado, os números de **1** a **7** escolhem as cores, na ordem dos botões. As setas movem o cursor, e **Espaço** escolhe a cor da casa.",
            "**Dica** (tecla **H**) mostra uma cor que ainda leva até o fim. Se as jogadas não bastarem mais, ela diz até onde voltar. Peça outra vez para aplicá-la.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { FloodScreen(store: store) }
    public static func makeArtwork() -> some View { FloodArtwork() }
}

private struct FloodScreen: View {
    @State private var session: GameSession<FloodRules>
    @State private var hints: HintAssistant<FloodRules, FloodHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<FloodRules>(game: FloodModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session) { FloodRules.hint(for: $0, name: FloodInk.name) })
    }

    var body: some View {
        GameScaffold(
            FloodModule.info, session: session,
            caption: { state in "\(state.size.rows) × \(state.size.columns) · \(session.options.level.title)" },
            result: { state, outcome in
                outcome == .solved
                    ? GameResult("Uma cor só", "Em \(quantity(state.trail.count, "jogada", "jogadas")), de \(state.limit) possíveis.")
                    : GameResult("As jogadas acabaram", "Desfaça algumas para tentar outro caminho.", symbol: "arrow.uturn.backward")
            },
            board: { state in
                FloodBoardView(state: state, hint: hints.hint, session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.side) {
                    ForEach(FloodOptions.sides, id: \.self) { Text("\($0) × \($0)").tag($0) }
                }
                Picker("Cores", selection: options.colors) {
                    ForEach(FloodOptions.colorCounts, id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Dificuldade", selection: options.level) {
                    ForEach(FloodLevel.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in new.trail.count > old.trail.count ? .place : .slide }
    }
}
