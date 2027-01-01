import ChimeKit
import MapRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum MapModule: GameModule {
    public static let info = GameInfo(
        id: "map",
        title: "Mapa",
        tagline: "Pinte o mapa com quatro cores, sem repetir entre vizinhas.",
        family: .logic,
        rules: [
            "Pinte cada região com uma das **quatro cores**.",
            "Duas regiões que dividem um trecho de fronteira precisam ter cores **diferentes**. Encostar só em uma ponta não conta.",
            "As regiões com um **ponto** já vêm pintadas e não mudam.",
            "Todo mapa tem **uma única solução** e se resolve sem chutar.",
        ],
        controls: [
            "Escolha uma tinta e clique nas regiões. Clicar de novo com a mesma tinta limpa.",
            "Arraste de uma região pintada até outra para levar a cor.",
            "Com **Anotar** ligado (tecla **N**), a tinta vira anotação. **Anotar tudo** marca as cores que nenhuma vizinha tem.",
            "No teclado, **1** a **4** escolhem a tinta. As setas andam pelas regiões; com uma marcada, o número já pinta, "
                + "**Espaço** repete a tinta e **Delete** limpa.",
            "**Formas** mostra um desenho para cada cor.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { MapScreen(store: store) }
    public static func makeArtwork() -> some View { MapArtwork() }
}

private struct MapScreen: View {
    @State private var session: GameSession<MapRules>
    @State private var hints: HintAssistant<MapRules, MapHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<MapRules>(game: MapModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: MapRules.hint))
    }

    var body: some View {
        GameScaffold(
            MapModule.info, session: session,
            caption: caption,
            result: { _, _ in GameResult("Mapa pronto", "Quatro cores bastaram, e nenhuma vizinha se repete.") },
            board: { state in
                MapBoardView(state: state, hint: hints.hint, session: session, requestHint: hints.request)
                    .hints(hints, goesBeside: false)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(MapSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(MapDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.colors.count { $0 != nil }, new.colors.count { $0 != nil })
            }
    }

    private func caption(_ state: MapState) -> String {
        let empty = state.colors.count { $0 == nil }
        let rest = switch empty {
        case 0: state.isSolved ? "completo" : "há vizinhas iguais"
        case 1: "falta 1 região"
        default: "faltam \(empty)"
        }
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
