import ChimeKit
import LatinKit
import SuiteCore
import SuiteUI
import SwiftUI
import TowersRules

public enum TowersModule: GameModule {
    public static let info = GameInfo(
        id: "towers",
        title: "Torres",
        tagline: "Levante uma cidade que mostre o número certo de torres de cada lado.",
        family: .logic,
        rules: [
            "Cada casa tem uma torre, e o número é a **altura** dela.",
            "Em cada **linha** e em cada **coluna**, todas as alturas aparecem uma vez, sem repetir.",
            "O número na borda diz **quantas torres se veem** dali, olhando pela fileira.",
            "Uma torre esconde todas as mais baixas que estão atrás dela.",
            "Todo tabuleiro tem **uma única solução** e se resolve sem chutar.",
        ],
        controls: [
            "Clique em uma casa e depois no número, ou digite o número no teclado.",
            "Com **Anotar** ligado (tecla **N**), os números viram anotações pequenas.",
            "**Apagar** (tecla **Delete**) limpa a casa. **Anotar tudo** escreve o que ainda não está na linha nem na coluna.",
            "Use as setas para andar pelo tabuleiro.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo. Ela pode escrever um número ou anotar o que sobrou.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { TowersScreen(store: store) }
    public static func makeArtwork() -> some View { TowersArtwork() }
}

private struct TowersScreen: View {
    @State private var session: GameSession<TowersRules>
    @State private var hints: HintAssistant<TowersRules, LatinHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<TowersRules>(game: TowersModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: TowersRules.hint))
    }

    var body: some View {
        GameScaffold(
            TowersModule.info, session: session,
            caption: caption,
            result: { _, _ in GameResult("Cidade pronta", "De cada lado se vê o número certo de torres.") },
            board: { state in
                TowersBoardView(state: state, hint: hints.hint, session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(TowersSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(LatinDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.entries.values.count { $0 != 0 }, new.entries.values.count { $0 != 0 })
            }
    }

    private func caption(_ state: TowersState) -> String {
        let empty = state.entries.values.count { $0 == 0 }
        let rest = switch empty {
        case 0: state.isSolved ? "completa" : "há algo errado"
        case 1: "falta 1 torre"
        default: "faltam \(empty) torres"
        }
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
