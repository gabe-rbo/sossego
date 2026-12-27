import ChimeKit
import MahjongRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum MahjongModule: GameModule {
    public static let info = GameInfo(
        id: "mahjong",
        title: "Paciência Mahjong",
        tagline: "Tire os pares de peças livres até limpar a mesa.",
        family: .solitaire,
        rules: [
            "Tire as peças **de duas em duas**, com a mesma figura, até a mesa ficar vazia.",
            "Só sai peça **livre**: sem nada em cima e com o lado esquerdo ou o direito aberto. As presas ficam mais escuras.",
            "Cada figura aparece quatro vezes. A ordem em que você tira os pares muda o que sobra.",
            "Toda mesa tem solução. Se travar, desfaça até onde quiser.",
        ],
        controls: [
            "Clique em uma peça livre e depois no par dela.",
            "**Setas** movem o cursor entre as peças livres, **Espaço** ou **Return** escolhe, **Esc** larga.",
            "**H** mostra um par que leva a limpar a mesa; apertando de novo, ele é tirado.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { MahjongScreen(store: store) }
    public static func makeArtwork() -> some View { MahjongArtwork() }
}

private struct MahjongScreen: View {
    @State private var session: GameSession<MahjongRules>
    @State private var assistant: HintAssistant<MahjongRules, MahjongRules.Hint>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        let session = GameSession<MahjongRules>(game: MahjongModule.info.id, store: store)
        let hints = MahjongRules.Hints()
        _session = State(initialValue: session)
        _assistant = State(initialValue: HintAssistant(session: session) { hints.hint(for: $0) })
    }

    var body: some View {
        GameScaffold(
            MahjongModule.info, session: session, backdrop: Theme.felt,
            caption: { state in
                "\(state.options.layout.title) · \(state.remaining) de \(state.options.layout.tileCount) peças"
            },
            result: { _, _ in
                GameResult("Mesa limpa", "Todas as peças saíram, aos pares.")
            },
            board: { state in
                MahjongBoard(
                    state: state, canAct: session.acceptsInput, hint: assistant.hint,
                    play: { session.play($0) }, askHint: { assistant.request() },
                    undo: session.canUndo ? { session.undo() } : nil,
                    sound: { chimes.play($0) })
                    .onChange(of: state) { assistant.clear() }
            },
            optionsForm: { options in
                Picker("Disposição", selection: options.layout) {
                    ForEach(MahjongLayout.allCases, id: \.self) { layout in
                        Text("\(layout.title), \(layout.tileCount) peças").tag(layout)
                    }
                }
            })
            .hintButton(assistant)
            .sounds(chimes, music: music, in: session) { _, _ in .stone }
    }
}

private struct MahjongArtwork: View {
    var body: some View {
        ZStack {
            Theme.felt
            Canvas { context, size in
                // Três peças embaixo e uma em cima.
                let spots = [MahjongSpot(0, 0, 0), MahjongSpot(2, 0, 0), MahjongSpot(4, 0, 0), MahjongSpot(2, 0, 1)]
                let metrics = MahjongMetrics(spots: spots, fitting: CGSize(width: size.width * 0.8, height: size.height * 0.8))
                context.translateBy(x: size.width * 0.1, y: size.height * 0.1)
                let faces = [0, 18, 9, 20]
                for index in metrics.order {
                    if index == 3 { MahjongPaint.shadow(under: [index], metrics, context: &context) }
                    MahjongPaint.draw(face: faces[index], in: metrics.face(index), depth: metrics.depth,
                                      look: .free, context: &context)
                }
            }
        }
    }
}
