import ChimeKit
import DamasRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum DamasModule: GameModule {
    public static let info = GameInfo(
        id: "damas",
        title: "Damas",
        tagline: "Capture tudo, na regra brasileira, na russa ou na sua.",
        family: .board,
        rules: [
            "Vence quem capturar todas as peças do adversário ou deixá-lo sem lances.",
            "A **pedra** anda uma casa na diagonal, para a frente. Captura saltando sobre a peça vizinha, e continua enquanto houver o que capturar.",
            "A pedra que termina o lance na última fileira vira **dama**. Na variante brasileira, a dama anda quantas casas quiser na diagonal.",
            "**Captura obrigatória:** havendo captura, é preciso capturar. Pela **lei da maioria**, vale só a sequência que leva mais peças. As peças que podem capturar aparecem marcadas.",
            "As peças capturadas só saem do tabuleiro no fim do lance, e nenhuma pode ser saltada duas vezes.",
            "**Empate:** a mesma posição pela terceira vez, muitos lances seguidos só de damas, ou um final pequeno que passa do limite de lances. Os limites mudam com a variante.",
            "Em **Novo jogo** você escolhe a variante: brasileira (8 por 8), internacional (10 por 10), russa, americana ou **perde-ganha**, em que vence quem ficar sem peças ou sem lances. Cada regra também pode ser mudada separadamente.",
        ],
        controls: [
            "Clique em uma peça e depois no destino, ou arraste a peça.",
            "Numa captura com vários saltos, clique direto na casa final. Se houver mais de um caminho, clique parada por parada.",
            "Use as **setas** e **Espaço** para escolher a peça e o destino. **Esc** desmarca.",
            "**Virar o tabuleiro**, na barra de ferramentas, troca o lado de baixo.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { DamasScreen(store: store) }
    public static func makeArtwork() -> some View { DamasArtwork() }
}

private struct DamasScreen: View {
    @State private var session: GameSession<DamasRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    @State private var isFlipped = false

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: DamasModule.info.id, store: store,
            computer: .players(pause: .milliseconds(500)) { state, _ in
                guard case .computer(let level) = state.opponent, let seat = state.computerSeat else { return [:] }
                return [seat: DamasComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            DamasModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                DamasTable(state: state, session: session, isBlackAtBottom: (state.humanColor == .black) != isFlipped)
                    .id(session.match?.seed)
            },
            optionsForm: { DamasOptionsForm(options: $0) })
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
    private func cue(_ old: DamasRules.State, _ new: DamasRules.State) -> Cue? {
        new.lastMove?.isCapture == true ? .capture : .place
    }

    private func caption(_ state: DamasState) -> String {
        if let ending = state.ending { return (ending.winner == nil ? "Empate · " : "") + explanation(ending, state) }
        let isHuman = state.position.sideToMove == state.humanColor
        if state.computerSeat != nil, !isHuman { return RoomNames.opponentTurn }
        let turn = state.computerSeat == nil ? "Vez das \(state.position.sideToMove.name.lowercased())" : "Sua vez"
        let mustCapture = state.position.rules.mandatoryCapture && state.legalMoves.first?.isCapture == true
        return mustCapture ? "\(turn) · captura obrigatória" : turn
    }

    /// Uma frase sem ponto final, que serve no subtítulo e no aviso do fim.
    private func explanation(_ ending: DamasState.Ending, _ state: DamasState) -> String {
        switch ending {
        case .noMoves(let winner):
            state.position.rules.fewestWins ? giveawayExplanation(winner, state)
                : state.position.count(of: winner.opposite) == 0
                ? "As \(winner.name.lowercased()) capturaram tudo"
                : "As \(winner.opposite.name.lowercased()) ficaram sem lances"
        case .repetition: "A mesma posição apareceu três vezes"
        case .kingMoves: "Foram \(state.position.rules.kingMoveLimit) lances seguidos só de damas"
        case .endgame: "O final passou do limite de lances"
        }
    }

    private func giveawayExplanation(_ winner: DamasColor, _ state: DamasState) -> String {
        "No perde-ganha, as \(winner.name.lowercased()) ficaram sem \(state.position.count(of: winner) == 0 ? "peças" : "lances")"
    }

    private func result(_ state: DamasState, _: GameOutcome) -> GameResult {
        let message = state.ending.map { explanation($0, state) + "." } ?? ""
        guard let winner = state.ending?.winner else {
            return GameResult("Empate", message, symbol: "equal.circle.fill")
        }
        if state.computerSeat == nil {
            return GameResult("Vitória das \(winner.name.lowercased())", message, symbol: "crown.fill")
        }
        return winner == state.humanColor
            ? GameResult("Você venceu", message, symbol: "crown.fill")
            : GameResult("Você perdeu", message, symbol: "flag.fill")
    }
}

struct DamasOptionsForm: View {
    @Binding var options: DamasRules.Options
    @State private var showsRules = false

    var body: some View {
        PresetPicker(selection: $options.rules, presets: [
            ("Brasileira", .brazilian), ("Internacional", .international), ("Russa", .russian), ("Americana", .american),
            ("Perde-ganha", .giveaway),
        ])
        OpponentPicker($options.opponent)
        if options.opponent.level != nil {
            Picker("Suas peças", selection: $options.humanColor) {
                ForEach(DamasRules.ColorChoice.allCases, id: \.self) { Text($0.name).tag($0) }
            }
        }
        // Em um popover próprio: a janela de opções não cresce depois de aberta.
        LabeledContent("Regras") {
            Button("Ajustar…") { showsRules = true }
                .popover(isPresented: $showsRules, arrowEdge: .leading) { DamasRulesForm(rules: $options.rules) }
        }
    }
}

struct DamasRulesForm: View {
    @Binding var rules: DamasRuleSet

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras").font(.headline)
            Form {
                Picker("Tabuleiro", selection: $rules.side) {
                    ForEach(DamasRuleSet.sides, id: \.self) { Text("\($0) por \($0)").tag($0) }
                }
                Toggle("Perde-ganha: vence quem ficar sem peças", isOn: Binding {
                    rules.fewestWins
                } set: {
                    rules.fewestWins = $0
                    if $0 { rules.mandatoryCapture = true }
                })
                Toggle("Captura obrigatória", isOn: $rules.mandatoryCapture)
                    .disabled(rules.fewestWins)
                Toggle("Lei da maioria", isOn: $rules.majorityCapture)
                Toggle("Pedra captura para trás", isOn: $rules.menCaptureBackward)
                Toggle("Dama anda várias casas", isOn: $rules.flyingKings)
                Toggle("Pedra vira dama no meio da captura", isOn: $rules.crownsMidCapture)
                Toggle("Pretas começam", isOn: $rules.darkStarts)
                Picker("Empate só com damas", selection: $rules.kingMoveLimit) {
                    ForEach(DamasRuleSet.kingMoveLimits, id: \.self) { Text("\($0) lances").tag($0) }
                }
                Toggle("Finais de até duas peças empatam em 5 lances", isOn: $rules.shortEndgames)
                Toggle("Três contra uma dama empatam em 16 lances", isOn: Binding {
                    rules.loneKingLimit > 0
                } set: { rules.loneKingLimit = $0 ? 16 : 0 })
            }
            .formStyle(.columns)
            .fixedSize()
        }
        .padding(16)
    }
}

/// O tabuleiro e, quando a janela é larga, o painel ao lado.
private struct DamasTable: View {
    let state: DamasState
    let session: GameSession<DamasRules>
    let isBlackAtBottom: Bool

    var body: some View {
        GeometryReader { proxy in
            let panel: CGFloat = 220
            let gap: CGFloat = 24
            let side = CGFloat(state.position.geometry.side)
            let showsPanel = proxy.size.width - panel - gap >= min(proxy.size.height, 400)
            let width = showsPanel ? proxy.size.width - panel - gap : proxy.size.width
            let cell = max(1, min(GridMetrics.largestCell, min(width, proxy.size.height) / side).rounded(.down))
            HStack(spacing: gap) {
                DamasBoard(state: state, session: session, isBlackAtBottom: isBlackAtBottom, cell: cell)
                    .zIndex(1)
                if showsPanel {
                    DamasSidePanel(state: state, session: session, isBlackAtBottom: isBlackAtBottom)
                        .frame(width: panel, height: cell * side)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
