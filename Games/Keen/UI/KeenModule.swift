import ChimeKit
import KeenRules
import LatinKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum KeenModule: GameModule {
    public static let info = GameInfo(
        id: "keen",
        title: "Contas cercadas",
        tagline: "Preencha o quadrado para que cada cercado dê a conta certa.",
        family: .logic,
        rules: [
            "Em cada **linha** e em cada **coluna**, todos os números aparecem uma vez, sem repetir.",
            "Cada **cercado** mostra um resultado e uma conta, que se faz com todos os números dele, em qualquer ordem.",
            "**Diferença** (−) é o maior menos o menor. **Divisão** (÷) é o maior dividido pelo menor.",
            "Dentro de um cercado, um número pode repetir se estiver em linhas e colunas diferentes.",
            "A casa sozinha em um cercado já mostra o próprio número.",
            "Todo tabuleiro tem **uma única solução** e se resolve sem chutar.",
        ],
        controls: [
            "Clique em uma casa e depois no número, ou digite o número no teclado.",
            "Com **Anotar** ligado (tecla **N**), os números viram anotações pequenas.",
            "**Apagar** (tecla **Delete**) limpa a casa. **Anotar tudo** escreve o que ainda não está na linha nem na coluna.",
            "Use as setas para andar pelo tabuleiro.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo. Ela pode escrever um número ou anotar o que sobrou.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { KeenScreen(store: store) }
    public static func makeArtwork() -> some View { KeenArtwork() }
}

private struct KeenScreen: View {
    @State private var session: GameSession<KeenRules>
    @State private var hints: HintAssistant<KeenRules, LatinHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<KeenRules>(game: KeenModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: KeenRules.hint))
    }

    var body: some View {
        GameScaffold(
            KeenModule.info, session: session,
            caption: caption,
            result: { _, _ in GameResult("Contas fechadas", "Cada cercado deu o resultado que pedia.") },
            board: { state in
                KeenBoardView(state: state, hint: hints.hint, session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(KeenSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Contas", selection: options.arithmetic) {
                    ForEach(KeenArithmetic.allCases, id: \.self) { Text($0.title).tag($0) }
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

    private func caption(_ state: KeenState) -> String {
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
