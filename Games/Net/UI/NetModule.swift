import ChimeKit
import NetRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum NetModule: GameModule {
    public static let info = GameInfo(
        id: "net",
        title: "Rede",
        tagline: "Gire as peças até ligar a rede inteira.",
        family: .logic,
        rules: [
            "Gire as peças até que **todas** fiquem ligadas em uma rede só.",
            "A rede **não pode ter circuito fechado** nem ponta solta.",
            "A energia sai da **fonte**, o quadrado no centro, e mostra o que já está ligado a ela.",
            "Os braços não atravessam a borda: o tabuleiro não dá a volta.",
        ],
        controls: [
            "Clique em uma peça para girar no sentido horário; com o botão direito, no anti-horário.",
            "**Shift** com clique ou arrasto trava e destrava peças. Uma peça travada não gira.",
            "No teclado, use as setas, **Espaço** ou **D** para o horário, **A** para o anti-horário "
                + "e **W** para meia-volta.",
            "A tecla **L** trava ou destrava a peça.",
            "**Dica** (tecla **H**) mostra onde uma peça precisa ficar. Peça outra vez para aplicar.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { NetScreen(store: store) }
    public static func makeArtwork() -> some View { NetArtwork() }
}

private struct NetScreen: View {
    @State private var session: GameSession<NetRules>
    @State private var hints: HintAssistant<NetRules, NetHint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<NetRules>(game: NetModule.info.id, store: store)
        _session = State(initialValue: session)
        _hints = State(initialValue: HintAssistant(session: session, find: NetRules.hint))
    }

    var body: some View {
        // Uma análise por posição, usada pelo subtítulo e pelo tabuleiro.
        let analysis = session.state.map { NetAnalysis(of: $0) }

        GameScaffold(
            NetModule.info, session: session,
            caption: { state in caption(state, analysis ?? NetAnalysis(of: state)) },
            result: { _, _ in
                GameResult("Rede completa", "Todas as peças recebem energia.", symbol: "bolt.circle.fill")
            },
            board: { state in
                NetBoardView(
                    state: state, analysis: analysis ?? NetAnalysis(of: state), hint: hints.hint,
                    session: session, requestHint: hints.request)
                    .hints(hints)
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.size) {
                    ForEach(NetSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(NetDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            })
            .hintButton(hints)
            .sounds(chimes, music: music, in: session) { old, new in old.pieces != new.pieces ? .place : .select }
    }

    private func caption(_ state: NetState, _ analysis: NetAnalysis) -> String {
        let options = session.options
        return "\(options.size.title), \(options.difficulty.title.lowercased()) · "
            + "\(analysis.powered.count) de \(state.board.size.count) ligadas"
    }
}
