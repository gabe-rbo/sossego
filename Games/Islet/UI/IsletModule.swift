import ArcadeKit
import ChimeKit
import IsletRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum IsletModule: GameModule {
    public static let info = GameInfo(
        id: "islet",
        title: "Ilhéu",
        tagline: "Erga uma vila numa ilha, onde cada obra vale pela vizinhança.",
        family: .board,
        rules: [
            "Construa com as obras que estão na mão. Cada uma **soma ou tira pontos** conforme o que há a até dois "
                + "quadrados dela. Antes de construir, a ilha mostra a conta.",
            "Ao bater a meta, escolha um de **dois lotes** de obras. A meta seguinte fica mais longe.",
            "Com pontos bastantes numa ilha, dá para **navegar** até outra, levando a mão e os pontos.",
            "A partida acaba quando não há obra que caiba nem lote a escolher, ou quando você **encerra a vila**.",
        ],
        controls: [
            "Escolha a obra na lista e **clique** na ilha.",
            "No teclado, **1** a **7** escolhem a obra, as **setas** movem e **Espaço** constrói.",
            "Com lotes à escolha, **1** e **2** ficam com um deles. **N** navega.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { IsletScreen(store: store) }

    public static func makeArtwork() -> some View { IsletArtwork() }
}

private struct IsletScreen: View {
    @State private var session: GameSession<IsletRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(game: IsletModule.info.id, store: store))
        records = ScoreRecords(game: IsletModule.info.id, store: store)
    }

    var body: some View {
        GameScaffold(
            IsletModule.info, session: session,
            caption: { state in "Ilha \(state.island) · \(quantity(state.score, "ponto", "pontos")) · recorde \(tally(max(best, state.score)))" },
            result: { state, _ in
                if state.score > best {
                    GameResult("Novo recorde!", "\(quantity(state.score, "ponto", "pontos")), até a ilha \(state.island).",
                               symbol: "trophy.fill")
                } else {
                    GameResult("Vila pronta", "\(quantity(state.score, "ponto", "pontos")). O recorde é \(tally(best)).", symbol: "flag.checkered")
                }
            },
            board: { state in IsletBoard(state: state, session: session) },
            optionsForm: { options in
                Picker("Metas", selection: options.difficulty) {
                    ForEach(IsletOptions.Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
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
            if new.island > old.island { return .complete(step: 4) }
            // Escolher um pacote não muda a ilha.
            return new.buildings != old.buildings ? .place : .card
        }
    }
}
