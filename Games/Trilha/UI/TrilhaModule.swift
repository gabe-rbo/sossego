import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import TrilhaRules

public enum TrilhaModule: GameModule {
    public static let info = GameInfo(
        id: "trilha",
        title: "Trilha",
        tagline: "Alinhe três peças, tire as do adversário e prenda o resto.",
        family: .board,
        rules: [
            "As brancas começam. Primeiro cada um põe as suas **nove peças**, uma por vez, em qualquer ponto vazio.",
            "Três peças suas seguidas em uma linha formam uma **trilha**. Ao fechar uma, tire uma peça do adversário. As que estão em trilha ficam protegidas, a não ser que todas estejam.",
            "Depois de pôr todas, mova uma peça por vez para um ponto vizinho vazio, seguindo as linhas. Abrir e fechar a mesma trilha vale de novo.",
            "Quem fica com **três peças** pode voar: ir para qualquer ponto vazio.",
            "Perde quem fica com menos de três peças ou sem nenhuma jogada. É empate se a mesma posição aparecer três vezes ou depois de \(TrilhaPosition.quietMoves) lances de cada lado sem nenhuma captura.",
            "**Dica:** os pontos com quatro saídas, no meio do quadrado do meio, são os melhores para começar. Uma peça que vai e volta entre duas trilhas tira uma peça por lance.",
            "**Doze peças:** cada lado tem doze, e os cantos também se ligam por linhas diagonais. Se o tabuleiro encher, é empate.",
        ],
        controls: [
            "Clique em um ponto vazio para pôr uma peça. Depois, clique na peça e no destino, ou arraste.",
            "Ao fechar uma trilha, clique na peça marcada que quer tirar. Clicar de novo na sua peça, ou **Esc**, volta atrás.",
            "Use as **setas** para mover o cursor e **Espaço** para escolher.",
            "O ponto colorido indica a última peça jogada, e o X mostra de onde saiu uma peça tirada.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { TrilhaScreen(store: store) }
    public static func makeArtwork() -> some View { TrilhaArtwork() }
}

private struct TrilhaScreen: View {
    @State private var session: GameSession<TrilhaRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    @State private var choice = TrilhaChoice()

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: TrilhaModule.info.id, store: store,
            computer: .players(pause: .milliseconds(700)) { state, _ in
                guard case .computer(let level) = state.opponent, let seat = state.computerSeat else { return [:] }
                return [seat: TrilhaComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            TrilhaModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                TrilhaTable(state: state, session: session, choice: choice)
                    .id(session.match?.seed)
                    .onAppear { choice.clear() }
            },
            optionsForm: { TrilhaOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: session.state?.computerSeat.map { Seat(1 - $0.index) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: TrilhaRules.State, _ new: TrilhaRules.State) -> Cue? {
        guard let move = new.lastMove else { return nil }
        return !move.captures.isEmpty ? .capture : move.from == nil ? .stone : .slide
    }

    private func caption(_ state: TrilhaState) -> String {
        if state.ending != nil { return "Fim de jogo" }
        let position = state.position, color = position.colorToMove
        if color.seat == state.computerSeat { return RoomNames.opponentTurn }
        if let closing = choice.closing {
            let left = choice.takes(in: state) - closing.taken.count
            return "Trilha! Tire \(left == 1 ? "uma peça" : "\(left) peças") do adversário"
        }
        let action = position.isPlacing ? "ponha uma peça"
            : position.canFly(color) ? "leve uma peça a qualquer ponto" : "mova uma peça"
        return (state.computerSeat == nil ? color.name : "Sua vez") + ": " + action
    }

    private func result(_ state: TrilhaState, _: GameOutcome) -> GameResult {
        guard case .won(let winner, let loss) = state.ending else {
            let message = switch state.ending {
            case .repetition: "A mesma posição apareceu três vezes."
            case .full: "O tabuleiro encheu sem nenhuma captura."
            default: "Foram \(TrilhaPosition.quietMoves) lances de cada lado sem nenhuma captura."
            }
            return GameResult("Empate", message, symbol: "equal.circle.fill")
        }
        if state.computerSeat == nil {
            let loser = winner.opposite.name.lowercased()
            return GameResult(
                "Vitória das \(winner.name.lowercased())",
                loss == .reduced ? "As \(loser) ficaram com menos de três peças." : "As \(loser) ficaram sem saída.",
                symbol: "crown.fill")
        }
        if winner == state.humanColor {
            return GameResult(
                "Você venceu", "\(RoomNames.opponent ?? "O computador") ficou " + (loss == .reduced ? "com menos de três peças." : "sem saída."), symbol: "crown.fill")
        }
        return GameResult(
            "Você perdeu", "Você ficou " + (loss == .reduced ? "com menos de três peças." : "sem saída."), symbol: "flag.fill")
    }
}

struct TrilhaOptionsForm: View {
    @Binding var options: TrilhaRules.Options
    @State private var showsRules = false

    var body: some View {
        Picker("Peças", selection: $options.rules.hasDiagonals) {
            Text("Nove").tag(false)
            Text("Doze, com diagonais").tag(true)
        }
        OpponentPicker($options.opponent)
        if options.opponent.level != nil {
            Picker("Suas peças", selection: $options.humanColor) {
                ForEach(TrilhaRules.ColorChoice.allCases, id: \.self) { Text($0.name).tag($0) }
            }
        }
        // Em um popover próprio: a janela de opções não cresce depois de aberta.
        LabeledContent("Regras") {
            Button("Ajustar…") { showsRules = true }
                .popover(isPresented: $showsRules, arrowEdge: .leading) { TrilhaRulesForm(rules: $options.rules) }
        }
    }
}

struct TrilhaRulesForm: View {
    @Binding var rules: TrilhaRuleSet

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras").font(.headline)
            Toggle("Com três peças, pode voar", isOn: $rules.allowsFlying)
            Toggle("Fechar duas trilhas tira duas peças", isOn: $rules.doubleTakesTwo)
            Toggle("Peças em trilha são protegidas", isOn: $rules.protectsMills)
        }
        .fixedSize()
        .padding(16)
    }
}

/// O tabuleiro entre as faixas dos jogadores e, na janela larga, a lista de jogadas ao lado.
private struct TrilhaTable: View {
    let state: TrilhaState
    let session: GameSession<TrilhaRules>
    let choice: TrilhaChoice

    var body: some View {
        GeometryReader { proxy in
            let panel: CGFloat = 230, gap: CGFloat = 24, bars = 2 * (TrilhaPlayerBar.height + 8)
            let tall = proxy.size.height - bars
            let fits = proxy.size.width - panel - gap >= min(tall, 420)
            let width = fits ? proxy.size.width - panel - gap : proxy.size.width
            let side = min(width, tall)
            let cell = max(8, min(GridMetrics.largestCell, side / 7.48, (side - 24) / 7).rounded(.down))
            let length = cell * 7 + 2 * TrilhaBoard.margin(cell)
            // Quem está jogando contra o computador fica embaixo.
            let bottom = state.computerSeat == nil ? TrilhaColor.white : state.humanColor
            HStack(alignment: .top, spacing: gap) {
                VStack(spacing: 8) {
                    TrilhaPlayerBar(state: state, color: bottom.opposite)
                    TrilhaBoard(state: state, session: session, choice: choice, cell: cell)
                    TrilhaPlayerBar(state: state, color: bottom)
                }
                .frame(width: length)
                if fits { TrilhaMoveList(session: session).frame(width: panel, height: length + bars) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
