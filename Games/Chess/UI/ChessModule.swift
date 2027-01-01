import ChessRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum ChessModule: GameModule {
    public static let info = GameInfo(
        id: "xadrez",
        title: "Xadrez",
        tagline: "O clássico dos tabuleiros, contra o computador ou a dois.",
        family: .board,
        rules: [
            "Vence quem der **xeque-mate**: atacar o rei adversário sem que ele tenha como escapar.",
            "As brancas começam. Um peão que chega à última fileira é **promovido** a dama, torre, bispo ou cavalo.",
            "No **roque**, o rei anda duas casas e a torre passa para o outro lado dele. Só vale se nenhum dos dois se moveu, o caminho está livre e o rei não sai de xeque, não atravessa casa atacada nem termina em xeque.",
            "A captura **en passant** só vale logo depois de o peão adversário avançar duas casas.",
            "Há **empate** por rei afogado ou por falta de peças para dar mate.",
            "O empate também é automático quando a mesma posição aparece pela terceira vez ou após cinquenta lances de cada lado sem captura nem avanço de peão.",
        ],
        controls: [
            "Clique em uma peça e depois no destino, ou arraste a peça. Para o roque, mova o rei duas casas.",
            "Use as **setas** e **Espaço** para escolher a peça e o destino. **Esc** desmarca.",
            "Na promoção, clique na peça ou aperte **D** (dama), **T** (torre), **B** (bispo) ou **C** (cavalo). **Espaço** escolhe a dama e **Esc** cancela.",
            "**Virar o tabuleiro**, na barra de ferramentas, troca o lado de baixo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { ChessScreen(store: store) }
    public static func makeArtwork() -> some View { ChessArtwork() }
}

private struct ChessScreen: View {
    @State private var session: GameSession<ChessRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    @State private var isFlipped = false

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: ChessModule.info.id, store: store,
            computer: .players { state, _ in
                guard case .computer(let level) = state.opponent, let seat = state.computerSeat else { return [:] }
                return [seat: ChessComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            ChessModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                ChessTable(state: state, session: session, isBlackAtBottom: (state.humanColor == .black) != isFlipped)
                    .id(session.match?.seed)
            },
            optionsForm: optionsForm)
            .toolbar {
                ToolbarItem {
                    Button("Virar o tabuleiro", systemImage: "arrow.up.arrow.down") { isFlipped.toggle() }
                        .help("Virar o tabuleiro")
                }
            }
            .onChange(of: session.match?.seed) { isFlipped = false }
            .sounds(chimes, music: music, in: session, seat: session.state?.computerSeat.map { Seat(1 - $0.index) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: ChessRules.State, _ new: ChessRules.State) -> Cue? {
        new.captured.count > old.captured.count ? .capture : .place
    }

    private func caption(_ state: ChessState) -> String {
        if let ending = state.ending { return ending.explanation }
        let turn = if state.computerSeat == nil {
            "Vez das \(state.position.sideToMove.name.lowercased())"
        } else if state.position.sideToMove == state.humanColor {
            "Sua vez"
        } else {
            RoomNames.opponentTurn
        }
        return state.position.isInCheck ? "Xeque · \(turn)" : turn
    }

    private func result(_ state: ChessState, _: GameOutcome) -> GameResult {
        guard let winner = state.ending?.winner else {
            return GameResult("Empate", "\(state.ending?.explanation ?? "Partida encerrada").", symbol: "equal.circle.fill")
        }
        if state.computerSeat == nil {
            return GameResult("Vitória das \(winner.name.lowercased())", "Xeque-mate.", symbol: "crown.fill")
        }
        return winner == state.humanColor
            ? GameResult("Você venceu", RoomNames.opponent.map { "Xeque-mate em \($0)." } ?? "Xeque-mate no rei do computador.", symbol: "crown.fill")
            : GameResult("Você perdeu", "\(RoomNames.opponent ?? "O computador") deu xeque-mate.", symbol: "flag.fill")
    }

    @ViewBuilder private func optionsForm(_ options: Binding<ChessRules.Options>) -> some View {
        OpponentPicker(options.opponent)
        if options.wrappedValue.opponent.level != nil {
            Picker("Suas peças", selection: options.humanColor) {
                ForEach(ChessRules.ColorChoice.allCases, id: \.self) { Text($0.name).tag($0) }
            }
        }
    }
}

/// O tabuleiro e, quando a janela é larga, o painel ao lado.
private struct ChessTable: View {
    let state: ChessState
    let session: GameSession<ChessRules>
    let isBlackAtBottom: Bool

    var body: some View {
        GeometryReader { proxy in
            let panel: CGFloat = 220
            let gap: CGFloat = 24
            let showsPanel = proxy.size.width - panel - gap >= min(proxy.size.height, 400)
            let width = showsPanel ? proxy.size.width - panel - gap : proxy.size.width
            let cell = max(1, min(GridMetrics.largestCell, min(width, proxy.size.height) / 8).rounded(.down))
            // Uma só pilha: o tabuleiro não é recriado quando o painel aparece ou some.
            HStack(spacing: gap) {
                ChessBoard(state: state, session: session, isBlackAtBottom: isBlackAtBottom, cell: cell)
                    .zIndex(1)
                if showsPanel {
                    ChessSidePanel(state: state, session: session, isBlackAtBottom: isBlackAtBottom)
                        .frame(width: panel, height: cell * 8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct ChessArtwork: View {
    /// Casas contadas a partir do centro do cartão.
    private static let pieces: [(column: Int, row: Int, piece: ChessPiece)] = [
        (-1, 0, ChessPiece(.pawn, .white)), (0, 0, ChessPiece(.knight, .white)), (1, -1, ChessPiece(.king, .black)),
    ]

    var body: some View {
        Canvas { context, size in
            let cell = size.height / 2.6
            let origin = CGPoint(x: (size.width - cell) / 2, y: (size.height - cell) / 2 + cell * 0.2)
            func rect(_ column: Int, _ row: Int) -> CGRect {
                CGRect(x: origin.x + CGFloat(column) * cell, y: origin.y + CGFloat(row) * cell, width: cell, height: cell)
            }
            let reach = Int((size.width / cell).rounded(.up))
            for column in -reach...reach {
                for row in -2...2 {
                    let color = (column + row) % 2 == 0 ? ChessStyle.darkSquare : ChessStyle.lightSquare
                    context.fill(Path(rect(column, row)), with: .color(color))
                }
            }
            for item in Self.pieces {
                context.draw(item.piece, in: rect(item.column, item.row).insetBy(dx: cell * 0.04, dy: cell * 0.04))
            }
        }
    }
}
