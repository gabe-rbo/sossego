import ChimeKit
import ReversiRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum ReversiModule: GameModule {
    public static let info = GameInfo(
        id: "reversi",
        title: "Reversi",
        tagline: "Cerque as peças do adversário e vire o tabuleiro a seu favor.",
        family: .board,
        rules: [
            "As pretas começam. Na sua vez, ponha uma peça de modo que uma ou mais peças do adversário fiquem presas em linha reta entre ela e outra peça sua: na horizontal, na vertical ou na diagonal.",
            "Todas as peças presas **viram** e passam a ser suas. Só vale a jogada que vira pelo menos uma peça.",
            "Quem não tem onde jogar **passa a vez** automaticamente. A partida acaba quando ninguém pode jogar, em geral com o tabuleiro cheio.",
            "Vence quem terminar com mais peças. Com a mesma quantidade, é empate.",
            "**Dica:** um canto nunca pode ser virado. Procure conquistá-los e evite jogar nas casas vizinhas a um canto vazio. Ter muitas peças no começo costuma atrapalhar.",
            "**Começo livre:** o tabuleiro começa vazio e as quatro primeiras peças são postas nas casas do centro, uma de cada vez, sem virar nada.",
            "**Vence quem tiver menos:** o objetivo se inverte e os cantos deixam de ser um bom negócio.",
        ],
        controls: [
            "Clique em uma casa para jogar.",
            "Use as **setas** para mover o cursor e **Espaço** para jogar.",
            "Os pontos mostram onde você pode jogar. O botão **Mostrar jogadas possíveis**, na barra de ferramentas, liga e desliga os pontos.",
            "A marca colorida indica a última peça posta.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { ReversiScreen(store: store) }
    public static func makeArtwork() -> some View { ReversiArtwork() }
}

private struct ReversiScreen: View {
    @State private var session: GameSession<ReversiRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    @State private var showsPanel = true
    @AppStorage("reversi.mostraDestinos") private var showsTargets = true

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: ReversiModule.info.id, store: store,
            computer: .players(pause: .milliseconds(600)) { state, _ in
                guard case .computer(let level) = state.opponent, let seat = state.computerSeat else { return [:] }
                return [seat: ReversiComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            ReversiModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                ReversiTable(state: state, session: session, showsTargets: showsTargets, showsPanel: $showsPanel)
                    .id(session.match?.seed)
            },
            optionsForm: { ReversiOptionsForm(options: $0) })
            .toolbar {
                ToolbarItem {
                    Toggle("Mostrar jogadas possíveis", systemImage: "circle.dotted", isOn: $showsTargets)
                        .help(showsTargets ? "Esconder as jogadas possíveis" : "Mostrar as jogadas possíveis")
                }
            }
            .sounds(chimes, music: music, in: session, seat: session.state?.computerSeat.map { Seat(1 - $0.index) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: ReversiRules.State, _ new: ReversiRules.State) -> Cue? {
        .stone
    }

    /// Sem o painel, o placar vem no subtítulo. Um aviso de passagem de vez fica sozinho, para não ser cortado.
    private func caption(_ state: ReversiState) -> String {
        if state.position.isOver { return "Fim de jogo · " + score(state) }
        if let notice = passNotice(state) { return notice }
        let color = state.position.colorToMove
        let turn = state.computerSeat == nil ? "Vez das \(color.name.lowercased())"
            : color == state.humanColor ? "Sua vez" : showsPanel || RoomNames.opponent != nil ? RoomNames.opponentTurn : "Computador joga"
        return showsPanel ? turn : turn + " · " + score(state)
    }

    private func score(_ state: ReversiState) -> String {
        "Pretas \(state.position.count(of: .black)), Brancas \(state.position.count(of: .white))"
    }

    /// Quem ficou sem jogada. Na janela estreita, em menos palavras.
    private func passNotice(_ state: ReversiState) -> String? {
        let color = state.position.colorToMove
        guard state.computerSeat != nil else {
            guard let passed = state.passed else { return nil }
            return showsPanel
                ? "As \(passed.name.lowercased()) não tinham onde jogar. Vez das \(color.name.lowercased()) de novo"
                : "\(passed.name) sem jogada. \(color.name) de novo"
        }
        if let passed = state.passed {
            if passed == state.humanColor {
                return showsPanel
                    ? "Você não tinha onde jogar. \(RoomNames.opponent ?? "O computador") joga de novo"
                    : "Você ficou sem jogada e passa a vez"
            }
            return showsPanel
                ? "\(RoomNames.opponent ?? "O computador") não tinha onde jogar. Sua vez de novo"
                : "\(RoomNames.opponent ?? "Computador") sem jogada. Sua vez de novo"
        }
        guard color == state.humanColor else { return nil }
        // A resposta do computador apaga o aviso da posição, então ele vem do histórico.
        let sinceMine = reversiTurns(session.match).reversed()
            .prefix { !($0.color == state.humanColor && $0.point != nil) }
        guard sinceMine.contains(where: { $0.color == state.humanColor }) else { return nil }
        return showsPanel
            ? "Você ficou sem jogada e \(RoomNames.opponent ?? "o computador") jogou de novo. Sua vez"
            : "Você passou. Sua vez · " + score(state)
    }

    private func result(_ state: ReversiState, _: GameOutcome) -> GameResult {
        var message = "Placar final: \(score(state))."
        if session.options.fewestWins { message += " Vence quem tiver menos." }
        guard let winner = state.position.winner else {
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

struct ReversiOptionsForm: View {
    @Binding var options: ReversiRules.Options
    @State private var showsRules = false

    var body: some View {
        Picker("Tabuleiro", selection: $options.side) {
            ForEach(ReversiRules.sides.reversed(), id: \.self) { Text("\($0) por \($0)").tag($0) }
        }
        OpponentPicker($options.opponent)
        if options.opponent.level != nil {
            Picker("Suas peças", selection: $options.humanColor) {
                ForEach(ReversiRules.ColorChoice.allCases, id: \.self) { Text($0.name).tag($0) }
            }
        }
        // Em um popover próprio: a janela de opções não cresce depois de aberta.
        LabeledContent("Regras") {
            Button("Ajustar…") { showsRules = true }
                .popover(isPresented: $showsRules, arrowEdge: .leading) { ReversiRulesForm(options: $options) }
        }
    }
}

struct ReversiRulesForm: View {
    @Binding var options: ReversiRules.Options

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras").font(.headline)
            Toggle("Começo livre", isOn: $options.freeStart)
            Toggle("Vence quem tiver menos", isOn: $options.fewestWins)
        }
        .fixedSize()
        .padding(16)
    }
}

/// O tabuleiro e, quando a janela é larga, o painel ao lado.
private struct ReversiTable: View {
    let state: ReversiState
    let session: GameSession<ReversiRules>
    let showsTargets: Bool
    @Binding var showsPanel: Bool

    var body: some View {
        GeometryReader { proxy in
            let panel: CGFloat = 220
            let gap: CGFloat = 24
            let side = CGFloat(state.position.side)
            let fits = proxy.size.width - panel - gap >= min(proxy.size.height, 400)
            let width = fits ? proxy.size.width - panel - gap : proxy.size.width
            let cell = max(1, min(GridMetrics.largestCell, min(width, proxy.size.height) / side).rounded(.down))
            HStack(spacing: gap) {
                ReversiBoard(state: state, session: session, showsTargets: showsTargets, cell: cell)
                if fits {
                    ReversiSidePanel(state: state, session: session)
                        .frame(width: panel, height: cell * side)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: fits, initial: true) { showsPanel = fits }
        }
    }
}
