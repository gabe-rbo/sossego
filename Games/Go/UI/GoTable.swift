import GoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Onde ficam o tabuleiro e os controles. Com pouco espaço, o painel vira uma barra embaixo.
struct GoLayout {
    static let panelWidth: CGFloat = 230
    static let gap: CGFloat = 24
    static let barHeight: CGFloat = 54
    static let barGap: CGFloat = 8

    let isWide: Bool
    let cell: CGFloat
    /// Borda de madeira em volta das casas, onde ficam as coordenadas.
    let margin: CGFloat

    init(available: CGSize, side: Int, showsBar: Bool) {
        isWide = available.width - Self.panelWidth - Self.gap >= min(available.height, 400)
        let width = isWide ? available.width - Self.panelWidth - Self.gap : available.width
        let height = !isWide && showsBar ? available.height - Self.barHeight - Self.barGap : available.height
        let length = min(width, height)
        var cell = (length / CGFloat(side + 1)).rounded(.down)
        if cell < 26 { cell = ((length - 26) / CGFloat(side)).rounded(.down) }
        self.cell = max(1, min(GridMetrics.largestCell, cell))
        margin = max(13, (self.cell / 2).rounded(.down))
    }
}

struct GoTable: View {
    let state: GoState
    let session: GameSession<GoRules>
    let showsDanger: Bool
    @State private var confirmsResign = false

    /// A pessoa pode pôr pedra, passar ou desistir.
    private var canMove: Bool {
        state.phase == .playing && session.acceptsInput && state.computerSeat != state.turn.seat
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = GoLayout(available: proxy.size, side: state.board.side, showsBar: state.phase != .over)
            let actions = GoActions(state: state, session: session, canMove: canMove, confirmsResign: $confirmsResign)
            let board = GoBoardView(state: state, session: session, showsDanger: showsDanger, canMove: canMove,
                                    cell: layout.cell, margin: layout.margin, confirmsResign: $confirmsResign)
            let length = layout.cell * CGFloat(state.board.side) + 2 * layout.margin
            Group {
                if layout.isWide {
                    HStack(spacing: GoLayout.gap) {
                        board
                        GoSidePanel(state: state, actions: actions)
                            .frame(width: GoLayout.panelWidth, height: max(length, min(proxy.size.height, 440)))
                    }
                } else {
                    VStack(spacing: GoLayout.barGap) {
                        board
                        if state.phase != .over {
                            GoBar(state: state, actions: actions).frame(height: GoLayout.barHeight)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .confirmationDialog("Desistir da partida?", isPresented: $confirmsResign) {
            Button("Desistir", role: .destructive) { session.play(.resign) }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("As \(state.turn.opposite.name.lowercased()) vencem por desistência.")
        }
    }
}
