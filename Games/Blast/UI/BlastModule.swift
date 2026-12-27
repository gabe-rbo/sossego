import BlastRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum BlastModule: GameModule {
    public static let info = GameInfo(
        id: "blast",
        title: "Estopim",
        tagline: "Tatus, potes de pólvora e uma pedreira cheia de caixotes.",
        family: .action,
        rules: [
            "Solte potes de pólvora para quebrar **caixotes** e derrubar os outros tatus. O estouro sai em cruz, "
                + "para na rocha e no primeiro caixote, e acende os outros potes que alcançar. Ele também pega você.",
            "O último tatu de pé leva a **rodada**. Quem levar as rodadas combinadas ganha a partida.",
            "Caixotes deixam reforços: " + BlastItem.allCases.map { "**\($0.name)**, \($0.explanation)" }
                .joined(separator: "; ") + ".",
            "Quando o tempo acaba, a **chuva** alaga a pedreira de fora para dentro, um anel por vez, e o meio "
                + "uma casa de cada vez. As casas que vão alagar piscam antes. A água derruba até quem tem casco.",
        ],
        controls: [
            "Ande segurando as **setas** ou **W A S D**. **Espaço** solta um pote.",
            "Ou **clique** numa casa para o tatu ir até lá, e clique nele (ou no botão) para soltar um pote.",
            "Com duas pessoas: uma usa **W A S D** e **Espaço**; a outra, as **setas** e **Return**.",
            "**P** pausa e continua.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { BlastScreen(store: store) }

    public static func makeArtwork() -> some View { BlastArtwork() }
}

private struct BlastScreen: View {
    @State private var session: RealtimeSession<BlastRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.line)

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: BlastModule.info.id, store: store))
    }

    var body: some View {
        RealtimeScaffold(
            BlastModule.info, session: session,
            caption: { state in caption(state) },
            result: { state, outcome in result(state, outcome) },
            board: { _, _ in
                BlastBoard(session: session)
                    .background {
                        Live(session) { state, _ in
                            BlastEvents(session: session, chimes: chimes, values: .init(state)).equatable()
                        }
                    }
            },
            optionsForm: { form($0) })
        .sounds(chimes, music: music, in: session)
    }

    private func caption(_ state: BlastState) -> String {
        let left = state.options.seconds - state.clock / 60
        let rain = left > 0 ? "Chuva em \(left / 60):\(String(format: "%02d", left % 60))" : "A pedreira está alagando"
        let opponents = state.options.computers > 0 ? " · \(state.options.level.name)" : ""
        return "\(state.arena.name) · Rodada \(state.round) · \(rain)\(opponents)"
    }

    private func result(_ state: BlastState, _ outcome: GameOutcome) -> GameResult {
        let score = state.wins.indices
            .map { "\(TatuStyle.name($0, people: state.options.people)) \(state.wins[$0])" }
            .joined(separator: ", ")
        guard case .won(let seats) = outcome, let winner = seats.first?.index else {
            return GameResult("Empate", "Placar: \(score).", symbol: "equal.circle.fill")
        }
        if winner == 0, state.options.people == 1 {
            return GameResult("Você venceu!", "Placar: \(score).", symbol: "trophy.fill")
        }
        return GameResult("\(TatuStyle.all[winner].name) venceu", "Placar: \(score).", symbol: "flag.checkered")
    }

    @ViewBuilder
    private func form(_ options: Binding<BlastOptions>) -> some View {
        Picker("Pessoas", selection: options.people) {
            Text("Uma").tag(1)
            Text("Duas, no mesmo teclado").tag(2)
        }
        Picker("Tatus do computador", selection: computers(options)) {
            ForEach(options.wrappedValue.people == 1 ? 1...3 : 0...2, id: \.self) { Text("\($0)").tag($0) }
        }
        LevelPicker(options.level)
        Picker("Rodadas para vencer", selection: options.wins) {
            ForEach([1, 2, 3, 5], id: \.self) { Text("\($0)").tag($0) }
        }
        Picker("Pedreira", selection: options.arena) {
            Text("Muda a cada rodada").tag(BlastOptions.Arena?.none)
            ForEach(BlastOptions.Arena.allCases, id: \.self) { Text($0.name).tag(Optional($0)) }
        }
        Picker("Chuva depois de", selection: options.seconds) {
            ForEach([60, 90, 120, 180], id: \.self) { Text("\($0) s").tag($0) }
        }
        Toggle("Reforço Coice", isOn: options.kick)
        Toggle("Reforço Casco", isOn: options.shell)
        Toggle("Reforço Unha", isOn: options.dig)
    }

    /// Mantém o total entre dois e quatro tatus quando o número de pessoas muda.
    private func computers(_ options: Binding<BlastOptions>) -> Binding<Int> {
        Binding(
            get: { options.wrappedValue.normalized.computers },
            set: { options.wrappedValue.computers = $0 })
    }
}
