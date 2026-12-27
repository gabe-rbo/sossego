import ArcadeKit
import ChimeKit
import DobraRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum DobraModule: GameModule {
    public static let info = GameInfo(
        id: "dobra",
        title: "Dobra",
        tagline: "Deslize e dobre os números até não caber mais.",
        family: .classics,
        rules: [
            "As peças deslizam **todas juntas** na direção escolhida.",
            "Duas peças iguais que se encontram viram uma só, com **o dobro do valor**.",
            "Cada jogada faz nascer uma peça nova, um **2** ou, de vez em quando, um **4**.",
            "Alcance a **meta** e, se quiser, continue. A partida acaba quando não há mais como deslizar.",
        ],
        controls: [
            "Use as **setas** ou **W A S D**.",
            "Arraste o tabuleiro com o mouse, ou deslize **dois dedos** no trackpad.",
            "**Desfazer** volta a jogada, com a mesma peça nova se você repetir.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { DobraScreen(store: store) }
    public static func makeArtwork() -> some View { DobraArtwork() }
}

private struct DobraScreen: View {
    @State private var session: GameSession<DobraRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    private let records: ScoreRecords

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(game: DobraModule.info.id, store: store))
        records = ScoreRecords(game: DobraModule.info.id, store: store)
    }

    private var mode: String { "\(session.options.side)x\(session.options.side)" }

    var body: some View {
        GameScaffold(
            DobraModule.info, session: session,
            caption: caption,
            result: { state, outcome in
                outcome == .solved
                    ? GameResult("Meta cumprida", "Você chegou a \(state.largest) e fez \(quantity(state.score, "ponto", "pontos")).",
                                 symbol: "trophy.fill")
                    : GameResult("Sem espaço para deslizar",
                                 "Você chegou a \(state.largest) e fez \(quantity(state.score, "ponto", "pontos")).",
                                 symbol: "square.grid.3x3.fill")
            },
            board: { state in DobraBoardView(state: state, session: session) },
            optionsForm: { options in
                Picker("Tamanho", selection: options.side) {
                    ForEach(DobraOptions.sides, id: \.self) { Text("\($0) × \($0)").tag($0) }
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(DobraDifficulty.allCases, id: \.self) { difficulty in
                        let goal = DobraOptions(side: options.wrappedValue.side, difficulty: difficulty).goal
                        Text("\(difficulty.title): chegar a \(goal)").tag(difficulty)
                    }
                }
            })
            .onChange(of: session.state?.score) { _, score in
                if let score { records.submit(score, mode: mode) }
            }
            .sounds(chimes, music: music, in: session) { old, new in
                // A peça maior de todas merece um sino; as outras dobras, só a batida.
                if new.largest > old.largest, let top = new.exponents.max(), top >= 5 { return .complete(step: top - 5) }
                return new.score > old.score ? .place : .slide
            }
    }

    private func caption(_ state: DobraState) -> String {
        let best = max(records.best(mode), state.score)
        // O tamanho se vê no tabuleiro; sem ele, pontos e recorde de milhões cabem na janela menor.
        let goal = state.hasReachedGoal ? "Meta cumprida" : "Meta \(1 << state.goal)"
        return "\(goal) · \(quantity(state.score, "ponto", "pontos")) · recorde \(tally(best))"
    }
}
