import SuiteCore
import SuiteUI
import SwiftUI
import __NAME__Rules

public enum __NAME__Module: GameModule {
    public static let info = GameInfo(
        id: "__ID__",
        title: "__NAME__",
        tagline: "Apague todas as lâmpadas.",
        family: .logic,
        rules: ["Apertar uma lâmpada troca o estado dela e das vizinhas.", "Vence quem apagar todas."],
        controls: ["Clique em uma lâmpada, ou use as setas e **Espaço**."])

    public static func makeScreen(store: SaveStore) -> some View { __NAME__Screen(store: store) }

    public static func makeArtwork() -> some View {
        ZStack {
            Theme.glow
            Image(systemName: "lightbulb.fill").font(.system(size: 56)).foregroundStyle(Theme.block)
        }
    }
}

private struct __NAME__Screen: View {
    @State private var session: GameSession<__NAME__Rules>

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(game: __NAME__Module.info.id, store: store))
    }

    var body: some View {
        GameScaffold(
            __NAME__Module.info, session: session,
            caption: { state in "\(state.isLit.count { $0 }) acesas" },
            result: { _, _ in GameResult("Tudo apagado", "Você apagou todas as lâmpadas.") },
            board: { state in
                GridBoard(
                    size: state.size,
                    label: { state.isLit[state.size.index($0)] ? "acesa" : "apagada" },
                    onPointer: { event in
                        if event.phase == .began, let cell = event.cell { session.play(cell) }
                    },
                    onKey: { cell, press in
                        guard press.key == .space else { return false }
                        session.play(cell)
                        return true
                    },
                    draw: { context, metrics in
                        for point in state.size.points {
                            let isLit = state.isLit[state.size.index(point)]
                            let tile = Path(roundedRect: metrics.rect(point).insetBy(dx: 2, dy: 2), cornerRadius: 8)
                            context.fill(tile, with: .color(isLit ? Theme.glow : Theme.cell))
                            context.stroke(tile, with: .color(Theme.line))
                        }
                    })
            },
            optionsForm: { options in
                Picker("Tamanho", selection: options.side) {
                    ForEach([3, 5, 7], id: \.self) { Text("\($0) por \($0)").tag($0) }
                }
            })
    }
}
