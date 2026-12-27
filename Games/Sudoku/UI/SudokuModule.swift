import ChimeKit
import SudokuRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum SudokuModule: GameModule {
    public static let info = GameInfo(
        id: "sudoku",
        title: "Sudoku",
        tagline: "Cada número uma vez em cada linha, coluna e bloco.",
        family: .logic,
        rules: [
            "Preencha as casas vazias com os números de 1 ao tamanho do tabuleiro.",
            "Nenhum número se repete na mesma **linha**, **coluna** ou **bloco**.",
            "Com **diagonais**, os dois traços que cruzam o tabuleiro também não repetem números.",
            "Todo tabuleiro tem **uma única solução** e se resolve sem chutar.",
            "O nível diz o raciocínio mais difícil que o tabuleiro pede.",
        ],
        controls: [
            "Clique em uma casa e depois no número, ou digite o número no teclado.",
            "Com **Anotar** ligado (tecla **N**), os números viram anotações pequenas.",
            "**Apagar** (tecla **Delete**) limpa a casa. **Anotar tudo** escreve os candidatos de todas as casas.",
            "Use as setas para andar pelo tabuleiro.",
            "**Dica** (tecla **H**) explica o próximo número. Peça outra vez para escrevê-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { SudokuScreen(store: store) }
    public static func makeArtwork() -> some View { SudokuArtwork() }
}

private struct SudokuScreen: View {
    @State private var session: GameSession<SudokuRules>
    @State private var hints: HintAssistant<SudokuRules, SudokuHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<SudokuRules>(game: SudokuModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: SudokuRules.hint))
    }

    var body: some View {
        GameScaffold(
            SudokuModule.info, session: session,
            caption: caption,
            result: { _, _ in
                GameResult("Sudoku resolvido", "Cada número encontrou o seu lugar.", symbol: "checkmark.seal.fill")
            },
            board: { state in
                SudokuBoardView(state: state, hint: hints.hint, session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(SudokuSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(SudokuDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Diagonais (Sudoku X)", isOn: options.diagonals)
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.values.count { $0 != 0 }, new.values.count { $0 != 0 })
            }
    }

    private func caption(_ state: SudokuState) -> String {
        let empty = state.values.count { $0 == 0 }
        let rest = switch empty {
        case 0: state.conflicts.isEmpty ? "completo" : "com números repetidos"
        case 1: "1 casa vazia"
        default: "\(empty) casas vazias"
        }
        let options = session.options
        let variant = options.diagonals ? " com diagonais" : ""
        return "\(options.size.title)\(variant), \(options.difficulty.title.lowercased()) · \(rest)"
    }
}
