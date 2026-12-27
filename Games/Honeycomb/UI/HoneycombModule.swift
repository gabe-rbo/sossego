import ArcadeKit
import ChimeKit
import HoneycombRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum HoneycombModule: GameModule {
    public static let info = GameInfo(
        id: "honeycomb",
        title: "Favo",
        tagline: "Encaixe hexágonos e faça a paisagem crescer, sem pressa.",
        family: .board,
        rules: [
            "Ponha cada peça ao lado da paisagem. Vale qualquer encaixe, e cada lado que **combina** com o "
                + "vizinho rende 10 pontos.",
            "Uma peça cercada por seis vizinhos que combinam fica **perfeita**: 60 pontos e mais uma peça.",
            "Algumas peças fazem um **pedido**, como 2/5: junte aquele terreno, de borda em borda, até esse tanto "
                + "de peças. Atendido, rende 100 pontos e mais três peças.",
            "A partida acaba quando a pilha acaba.",
        ],
        controls: [
            "**Clique** numa casa livre para pôr a peça. Antes, o número mostra quanto ela renderia.",
            "Gire com o **botão direito**, com **R** e **Q**, ou pelos botões ao lado.",
            "No teclado, mova com as **setas** e ponha com **Espaço**.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { HoneycombScreen(store: store) }

    public static func makeArtwork() -> some View { HoneycombArtwork() }
}

private struct HoneycombScreen: View {
    @State private var session: GameSession<HoneycombRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(game: HoneycombModule.info.id, store: store))
        records = ScoreRecords(game: HoneycombModule.info.id, store: store)
    }

    var body: some View {
        GameScaffold(
            HoneycombModule.info, session: session,
            caption: { state in "\(quantity(state.score, "ponto", "pontos")) · recorde \(tally(max(best, state.score)))" },
            result: { state, _ in
                if state.score > best {
                    GameResult("Novo recorde!", "\(quantity(state.score, "ponto", "pontos")) em \(quantity(state.tiles.count, "peça", "peças")).",
                               symbol: "trophy.fill")
                } else {
                    GameResult("Paisagem pronta", "\(quantity(state.score, "ponto", "pontos")). O recorde é \(tally(best)).",
                               symbol: "flag.checkered")
                }
            },
            board: { state in HoneycombBoard(state: state, session: session) },
            optionsForm: { options in
                Picker("Partida", selection: options.length) {
                    ForEach(HoneycombOptions.Length.allCases, id: \.self) { Text($0.name).tag($0) }
                }
            })
        .onChange(of: session.isPreparing, initial: true) {
            if !session.isPreparing { best = records.best(session.options.recordMode) }
        }
        // Só a partida terminada vira recorde. Ao sair do fim (desfazendo ou recomeçando), relê o recorde.
        .onChange(of: session.status) {
            if !session.status.isFinished {
                best = records.best(session.options.recordMode)
            } else if let score = session.state?.score {
                records.submit(score, mode: session.options.recordMode)
            }
        }
        .onChange(of: session.options) { best = records.best(session.options.recordMode) }
        .sounds(chimes, music: music, in: session, ending: .win) { old, new in
            // Encaixe perfeito e pedido cumprido devolvem peças ao monte.
            new.remaining >= old.remaining ? .complete(step: 2) : .place
        }
    }
}
