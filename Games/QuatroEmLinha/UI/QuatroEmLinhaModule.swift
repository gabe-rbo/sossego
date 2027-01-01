import ChimeKit
import QuatroEmLinhaRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum QuatroEmLinhaModule: GameModule {
    public static let info = GameInfo(
        id: "quatroemlinha",
        title: "Quatro em linha",
        tagline: "Solte as peças nas colunas e feche uma linha de quatro.",
        family: .board,
        rules: [
            "As verdes começam. Na sua vez, solte uma peça em uma coluna. Ela cai até a casa livre mais baixa.",
            "Vence quem primeiro tiver **quatro peças seguidas** da sua cor: na horizontal, na vertical ou na diagonal.",
            "Se o quadro encher sem nenhuma linha, é empate.",
            "**Dica:** as colunas do meio entram em mais linhas. Procure criar duas ameaças ao mesmo tempo, porque o adversário só consegue fechar uma.",
            "**Tirar de baixo:** no lugar de soltar uma peça, você pode tirar uma peça **sua** da fileira de baixo, e a coluna inteira desce. Se isso formar linhas dos dois lados, vale a de quem jogou. Se a mesma posição aparecer três vezes, é empate.",
            "**Quem faz a linha perde:** o objetivo se inverte. Force o adversário a completar a linha dele.",
            "**Linha de cinco:** são precisas cinco peças seguidas. Fica melhor nos quadros maiores.",
        ],
        controls: [
            "Clique em qualquer casa de uma coluna para soltar a peça nela.",
            "No teclado, aperte o **número** da coluna, ou use as **setas** e **Espaço**.",
            "Para tirar uma peça de baixo, quando a regra vale, use as setas ao pé do quadro, clique na coluna com o botão direito ou aperte **T** na coluna do cursor.",
            "O contorno claro indica a última peça.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { QuatroEmLinhaScreen(store: store) }
    public static func makeArtwork() -> some View { QuatroEmLinhaArtwork() }
}

private struct QuatroEmLinhaScreen: View {
    @State private var session: GameSession<QuatroEmLinhaRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.line)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: QuatroEmLinhaModule.info.id, store: store,
            computer: .players(pause: .milliseconds(650)) { state, _ in
                guard case .computer(let level) = state.opponent, let seat = state.computerSeat else { return [:] }
                return [seat: QuatroEmLinhaComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            QuatroEmLinhaModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in FourTable(state: state, session: session).id(session.match?.seed) },
            optionsForm: { QuatroEmLinhaOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: session.state?.computerSeat.map { Seat(1 - $0.index) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: QuatroEmLinhaRules.State, _ new: QuatroEmLinhaRules.State) -> Cue? {
        if case .pop = new.lastMove { .slide } else { .place }
    }

    private func caption(_ state: FourState) -> String {
        if state.ending != nil { return "Fim de jogo" }
        let color = state.position.colorToMove
        if state.computerSeat == nil { return "Vez das \(color.name.lowercased())" }
        return color == state.humanColor ? "Sua vez, com as \(color.name.lowercased())" : RoomNames.opponentTurn
    }

    private func result(_ state: FourState, _: GameOutcome) -> GameResult {
        guard case .line(let winner) = state.ending else {
            return GameResult(
                "Empate",
                state.ending == .repetition
                    ? "A mesma posição apareceu três vezes." : "Não há mais onde jogar e ninguém fechou uma linha.",
                symbol: "equal.circle.fill")
        }
        let line = "linha de \(state.position.goal == 5 ? "cinco" : "quatro")"
        let isInverted = state.position.lineLoses
        let maker = isInverted ? winner.opposite : winner
        let message: String
        if state.computerSeat == nil {
            message = "As \(maker.name.lowercased()) fecharam uma \(line)" + (isInverted ? " e, nesta regra, perdem." : ".")
            return GameResult("Vitória das \(winner.name.lowercased())", message, symbol: "crown.fill")
        }
        message = (maker == state.humanColor ? "Você fechou uma \(line)" : "\(RoomNames.opponent ?? "O computador") fechou uma \(line)")
            + (isInverted ? ", e nesta regra isso perde." : ".")
        return winner == state.humanColor
            ? GameResult("Você venceu", message, symbol: "crown.fill")
            : GameResult("Você perdeu", message, symbol: "flag.fill")
    }
}

struct QuatroEmLinhaOptionsForm: View {
    @Binding var options: QuatroEmLinhaRules.Options
    @State private var showsRules = false

    var body: some View {
        Picker("Quadro", selection: $options.board) {
            ForEach(FourBoardSize.allCases, id: \.self) { Text("\($0.columns) por \($0.rows)").tag($0) }
        }
        OpponentPicker($options.opponent)
        if options.opponent.level != nil {
            Picker("Suas peças", selection: $options.humanColor) {
                ForEach(QuatroEmLinhaRules.ColorChoice.allCases, id: \.self) { Text($0.name).tag($0) }
            }
        }
        // Em um popover próprio: a janela de opções não cresce depois de aberta.
        LabeledContent("Regras") {
            Button("Ajustar…") { showsRules = true }
                .popover(isPresented: $showsRules, arrowEdge: .leading) { FourRulesForm(options: $options) }
        }
    }
}

struct FourRulesForm: View {
    @Binding var options: QuatroEmLinhaRules.Options

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras").font(.headline)
            Picker("Linha de", selection: $options.goal) {
                Text("Quatro").tag(4)
                Text("Cinco").tag(5)
            }
            .pickerStyle(.segmented)
            Toggle("Vale tirar uma peça sua de baixo", isOn: $options.allowsPop)
            Toggle("Quem faz a linha perde", isOn: $options.lineLoses)
        }
        .fixedSize()
        .padding(16)
    }
}

/// O quadro e, quando a janela é larga, o painel ao lado.
private struct FourTable: View {
    let state: FourState
    let session: GameSession<QuatroEmLinhaRules>

    var body: some View {
        GeometryReader { proxy in
            let panel: CGFloat = 220
            let gap: CGFloat = 24
            let wide = cell(proxy.size.width - panel - gap, proxy.size.height)
            let narrow = cell(proxy.size.width, proxy.size.height)
            let fits = wide >= min(narrow, 58)
            let cell = fits ? wide : narrow
            HStack(alignment: .top, spacing: gap) {
                FourBoardView(state: state, session: session, cell: cell)
                if fits {
                    FourSidePanel(state: state, session: session)
                        .frame(width: panel, height: height(cell))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func height(_ cell: CGFloat) -> CGFloat {
        cell * CGFloat(state.position.rows) + FourBoardView.margin(cell) + FourBoardView.foot(cell)
            + (state.position.allowsPop ? FourBoardView.popStrip : 0)
    }

    /// O maior lado de casa que cabe, em pontos inteiros.
    private func cell(_ width: CGFloat, _ available: CGFloat) -> CGFloat {
        var cell = min(GridMetrics.largestCell, width / (CGFloat(state.position.columns) + 0.32)).rounded(.down)
        while cell > 8, height(cell) > available { cell -= 1 }
        return max(8, cell)
    }
}
