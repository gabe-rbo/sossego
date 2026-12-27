import ChimeKit
import GoRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum GoModule: GameModule {
    public static let info = GameInfo(
        id: "go",
        title: "Go",
        tagline: "Cerque mais território que o adversário, pedra por pedra.",
        family: .board,
        rules: [
            "Vence quem terminar com mais **pontos**. Cada um põe uma pedra por vez nos **cruzamentos** das linhas; as pretas começam e as pedras não andam.",
            "**Liberdades** são os cruzamentos vazios ligados por uma linha a uma pedra. Pedras vizinhas da mesma cor formam um **grupo** e dividem as liberdades.",
            "**Captura:** um grupo que perde a última liberdade sai do tabuleiro.",
            "**Ko:** não vale jogada que repita uma posição que o tabuleiro já teve. Na prática, não dá para recapturar na hora uma pedra que acabou de capturar a sua.",
            "**Suicídio é proibido:** não se pode jogar onde a própria pedra ficaria sem liberdades, a não ser que a jogada capture.",
            "Quando não houver mais o que ganhar, **passe**. Depois de duas passadas seguidas vem a contagem.",
            "**Contagem por área** (regras chinesas): valem as pedras vivas no tabuleiro mais os pontos vazios que só uma cor cerca. As pedras mortas saem antes de contar.",
            "**Komi:** pontos extras das brancas por jogarem depois. O meio ponto evita empate.",
            "**Vantagem:** as pretas podem começar com pedras já postas; então as brancas jogam primeiro e o komi é de meio ponto.",
            "**Dica:** comece pelos cantos, depois as laterais, por último o centro.",
        ],
        controls: [
            "Clique em um cruzamento para pôr a pedra.",
            "Use as **setas** para mover o cursor e **Espaço** para jogar. **P** passa e **D** desiste.",
            "Na contagem, clique em um grupo (ou **Espaço**) para trocar entre vivo e morto. **Return** aceita o resultado e **C** volta a jogar.",
            "O anel tracejado marca grupos com **uma liberdade só**. O botão **Marcar pedras em perigo**, na barra de ferramentas, liga e desliga.",
            "O ponto vermelho marca a última pedra posta.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { GoScreen(store: store) }
    public static func makeArtwork() -> some View { GoArtwork() }
}

private struct GoScreen: View {
    @State private var session: GameSession<GoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    @AppStorage("go.pedrasEmPerigo") private var showsDanger = true

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: GoModule.info.id, store: store,
            computer: .players(pause: .milliseconds(400)) { state, _ in
                guard let level = state.options.opponent.level, let seat = state.computerSeat else { return [:] }
                return [seat: GoComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            GoModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                GoTable(state: state, session: session, showsDanger: showsDanger)
                    .id(session.match?.seed)
            },
            optionsForm: { GoOptionsForm(options: $0) })
            .toolbar {
                ToolbarItem {
                    Toggle("Marcar pedras em perigo", systemImage: "exclamationmark.circle", isOn: $showsDanger)
                        .help(showsDanger ? "Não marcar pedras em perigo" : "Marcar grupos com uma liberdade só")
                }
            }
            .sounds(chimes, music: music, in: session, seat: session.state?.computerSeat.map { Seat(1 - $0.index) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: GoRules.State, _ new: GoRules.State) -> Cue? {
        if new.phase != .playing || old.phase != .playing { return new.phase == old.phase ? .select : .turn }
        if new.captures != old.captures { return .capture }
        return new.passed != nil ? .turn : .stone
    }

    private func caption(_ state: GoState) -> String {
        switch state.phase {
        case .playing:
            let turn = GoText.turn(state)
            guard let passed = state.passed else { return turn }
            return "\(GoText.passed(passed)) · \(turn)"
        case .counting:
            return "Contagem · confira os grupos mortos"
        case .over:
            return GoText.outcome(state)
        }
    }

    private func result(_ state: GoState, _: GameOutcome) -> GameResult {
        var message = GoText.outcome(state) + "."
        if state.resigned == nil {
            let score = state.score
            message += " Pretas \(GoText.number(score.black)), brancas \(GoText.number(score.white))."
        }
        guard let winner = state.winner else { return GameResult("Empate", message, symbol: "equal.circle.fill") }
        if state.computerSeat == nil {
            return GameResult("Vitória das \(winner.name.lowercased())", message, symbol: "crown.fill")
        }
        return winner == state.humanColor
            ? GameResult("Você venceu", message, symbol: "crown.fill")
            : GameResult("Você perdeu", message, symbol: "flag.fill")
    }
}

/// Frases e números usados em mais de um lugar.
@MainActor
enum GoText {
    /// Meios pontos escritos como "7,5".
    static func number(_ half: Int) -> String { half % 2 == 0 ? "\(half / 2)" : "\(half / 2),5" }
    static func points(_ half: Int) -> String { number(half) + (half < 4 ? " ponto" : " pontos") }

    static func turn(_ state: GoState) -> String {
        guard state.computerSeat != nil else { return "Vez das \(state.turn.name.lowercased())" }
        return state.turn == state.humanColor ? "Sua vez" : RoomNames.opponent.map { "Vez de \($0)" } ?? "Pensando…"
    }

    static func passed(_ color: GoColor) -> String { "As \(color.name.lowercased()) passaram" }

    static func outcome(_ state: GoState) -> String {
        guard let winner = state.winner else { return "Empate" }
        if state.resigned != nil { return "\(winner.name) venceram por desistência" }
        let score = state.score
        return "\(winner.name) venceram por \(points(abs(score.black - score.white)))"
    }

    /// Letras sem o I, da esquerda para a direita.
    static func column(_ index: Int) -> String {
        let letters = Array("ABCDEFGHJKLMNOPQRST")
        return String(letters[index])
    }

    /// Números de baixo para cima.
    static func name(_ point: GridPoint, side: Int) -> String { column(point.column) + "\(side - point.row)" }
}
