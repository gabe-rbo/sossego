import ArcadeKit
import ChimeKit
import StainedGlassRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum StainedGlassModule: GameModule {
    public static let info = GameInfo(
        id: "stainedglass",
        title: "Vitral",
        tagline: "Troque os cacos e alinhe as cores.",
        family: .classics,
        rules: [
            "Troque dois cacos **vizinhos** para alinhar **três ou mais** da mesma cor. Eles saem, os de cima "
                + "caem e entram outros.",
            "Trios que se formam sozinhos na queda valem mais a cada vez.",
            "**Quatro** em linha deixam uma **faixa**, que leva a fileira ou a coluna. Duas fileiras cruzadas "
                + "deixam um **estouro**, que leva os vizinhos.",
            "**Cinco** em linha deixam uma **rosácea**: troque-a com um caco para levar todos os daquela cor.",
            "Em **30 jogadas**, faça o máximo de pontos. **Sem pressa** não acaba nunca.",
        ],
        controls: [
            "Arraste um caco para o lado, ou clique nele e depois no vizinho.",
            "No teclado, mova com as **setas**, escolha com **Espaço** e aperte a seta do vizinho.",
            "A lâmpada na barra mostra uma troca possível.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { StainedGlassScreen(store: store) }

    public static func makeArtwork() -> some View { StainedGlassArtwork() }
}

private struct StainedGlassScreen: View {
    @State private var session: GameSession<StainedGlassRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.line)
    @State private var hint: PaneSwap?
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(game: StainedGlassModule.info.id, store: store))
        records = ScoreRecords(game: StainedGlassModule.info.id, store: store)
    }

    var body: some View {
        GameScaffold(
            StainedGlassModule.info, session: session,
            caption: { state in
                let moves = state.movesLeft.map { $0 == 1 ? "1 jogada" : "\($0) jogadas" } ?? "Sem pressa"
                return "\(moves) · \(quantity(state.score, "ponto", "pontos")) · recorde \(tally(max(best, state.score)))"
            },
            result: { state, _ in
                if state.score > best {
                    GameResult("Novo recorde!", "\(quantity(state.score, "ponto", "pontos")) em 30 jogadas.", symbol: "trophy.fill")
                } else {
                    GameResult("Vitral pronto", "\(quantity(state.score, "ponto", "pontos")). O recorde é \(tally(best)).",
                               symbol: "flag.checkered")
                }
            },
            board: { state in StainedGlassBoard(state: state, session: session, hint: $hint) },
            optionsForm: { options in
                Picker("Modo", selection: options.mode) {
                    ForEach(StainedGlassOptions.Mode.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Cores", selection: options.colors) {
                    ForEach(StainedGlassOptions.colorCounts, id: \.self) { Text("\($0)").tag($0) }
                }
            })
        .toolbar {
            ToolbarItem {
                Button("Dica", systemImage: "lightbulb") {
                    hint = session.state.flatMap(StainedGlassRules.anyMove)
                }
                .disabled(!session.acceptsInput)
                .help("Mostrar uma troca possível")
            }
        }
        .sounds(chimes, music: music, in: session, ending: .win) { old, new in
            // Um trio dá 30 pontos; cascatas e peças especiais sobem a nota.
            new.score > old.score ? .complete(step: (new.score - old.score) / 60) : .slide
        }
        // O recorde mostrado é o de quando a partida abriu; o salvo acompanha os pontos.
        .onChange(of: session.isPreparing, initial: true) {
            if !session.isPreparing { best = records.best(session.options.recordMode) }
        }
        .onChange(of: session.state?.score) { _, score in
            guard let score else { return }
            if score == 0 { best = records.best(session.options.recordMode) }
            records.submit(score, mode: session.options.recordMode)
        }
    }
}
