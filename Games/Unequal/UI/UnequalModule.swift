import ChimeKit
import LatinKit
import SuiteCore
import SuiteUI
import SwiftUI
import UnequalRules

public enum UnequalModule: GameModule {
    public static let info = GameInfo(
        id: "unequal",
        title: "Desigualdades",
        tagline: "Preencha o quadrado respeitando quem é maior e quem é menor.",
        family: .logic,
        rules: [
            "Em cada **linha** e em cada **coluna**, todos os números aparecem uma vez, sem repetir.",
            "O sinal entre duas casas aponta para o número **menor**, como em 2 < 5.",
            "Casas vizinhas sem sinal podem ter qualquer ordem.",
            "Todo tabuleiro tem **uma única solução** e se resolve sem chutar.",
        ],
        controls: [
            "Clique em uma casa e depois no número, ou digite o número no teclado.",
            "Com **Anotar** ligado (tecla **N**), os números viram anotações pequenas.",
            "**Apagar** (tecla **Delete**) limpa a casa. **Anotar tudo** escreve o que ainda não está na linha nem na coluna.",
            "Use as setas para andar pelo tabuleiro.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo. Ela pode escrever um número ou anotar o que sobrou.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { UnequalScreen(store: store) }
    public static func makeArtwork() -> some View { UnequalArtwork() }
}

private struct UnequalScreen: View {
    @State private var session: GameSession<UnequalRules>
    @State private var hints: HintAssistant<UnequalRules, LatinHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<UnequalRules>(game: UnequalModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: UnequalRules.hint))
    }

    var body: some View {
        GameScaffold(
            UnequalModule.info, session: session,
            caption: caption,
            result: { _, _ in GameResult("Tudo em ordem", "Todos os sinais estão certos.") },
            board: { state in
                UnequalBoardView(state: state, hint: hints.hint, session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(UnequalSize.allCases, id: \.self) { Text($0.title).tag($0) }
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

    private func caption(_ state: UnequalState) -> String {
        let empty = state.entries.values.count { $0 == 0 }
        let rest = switch empty {
        case 0: state.isSolved ? "completo" : "há algo errado"
        case 1: "falta 1 número"
        default: "faltam \(empty) números"
        }
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
