import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import UndeadRules

public enum UndeadModule: GameModule {
    public static let info = GameInfo(
        id: "undead",
        title: "Monstros e espelhos",
        tagline: "Descubra quem mora em cada casa pelo que se vê da borda.",
        family: .logic,
        rules: [
            "Em cada casa sem espelho mora um **fantasma**, um **vampiro** ou um **zumbi**.",
            "Cada número da borda diz **quantos monstros se veem dali**. O olhar segue em linha reta e vira nos espelhos.",
            "O **vampiro** só se vê direto, antes do primeiro espelho.",
            "O **fantasma** só se vê pelo espelho, depois do primeiro.",
            "O **zumbi** se vê dos dois jeitos.",
            "No alto está quantos há de cada um. Um monstro não esconde o outro.",
        ],
        controls: [
            "Clique em uma casa para alternar: fantasma, vampiro, zumbi e vazia.",
            "Clique com o botão direito para anotar que ali mora **um de dois** monstros.",
            "Clique em um número da borda para ver o caminho do olhar: traço cheio antes do primeiro espelho, pontilhado depois.",
            "No teclado, use as setas e **F**, **V** ou **Z** para escolher o monstro. Com **Shift**, a tecla descarta aquele monstro nas anotações.",
            "**L** desenha o olhar do número seguinte, e **Shift** com **L**, o do anterior. **Esc** apaga o traço.",
            "**Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { UndeadScreen(store: store) }
    public static func makeArtwork() -> some View { UndeadArtwork() }
}

private struct UndeadScreen: View {
    @State private var session: GameSession<UndeadRules>
    @State private var hints: HintAssistant<UndeadRules, UndeadHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<UndeadRules>(game: UndeadModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: UndeadRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { UndeadAnalysis(of: $0) }

        GameScaffold(
            UndeadModule.info, session: session,
            caption: { state in caption(analysis ?? UndeadAnalysis(of: state)) },
            result: { _, _ in GameResult("Todos em casa", "Cada número vê os monstros que devia.") },
            board: { state in
                UndeadBoardView(
                    state: state, analysis: analysis ?? UndeadAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(UndeadSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(UndeadDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in
                .tally(old.marks.count { $0.isDecided }, new.marks.count { $0.isDecided })
            }
    }

    private func caption(_ analysis: UndeadAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + (analysis.isSolved ? "completo" : analysis.openCount == 0 ? "algo não bate" : analysis.openCount == 1 ? "falta 1" : "faltam \(analysis.openCount)")
    }
}
