import ChimeKit
import GomokuRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum GomokuModule: GameModule {
    public static let info = GameInfo(
        id: "gomoku",
        title: "Gomoku",
        tagline: "Alinhe cinco pedras antes do adversário.",
        family: .board,
        rules: [
            "As pretas começam. Na sua vez, ponha uma pedra em qualquer cruzamento livre. As pedras não saem mais do lugar.",
            "Vence quem primeiro tiver **cinco pedras seguidas** da sua cor: na horizontal, na vertical ou na diagonal.",
            "Se o tabuleiro encher sem nenhuma linha, é empate.",
            "**Dica:** três pedras seguidas com as duas pontas livres já são uma ameaça. Procure fazer duas ameaças com uma pedra só, porque o adversário só consegue responder a uma.",
            "**Quem começa tem vantagem.** As aberturas servem para equilibrar a partida.",
            "**Preta afastada:** a primeira preta vai no centro, e a segunda precisa ficar a pelo menos três casas dele.",
            "**Troca de cores:** quem começa põe três pedras, duas pretas e uma branca. O outro escolhe a cor, ou põe mais duas pedras e devolve a escolha. A pedra seguinte é sempre branca.",
            "**Exatamente cinco:** uma linha de seis ou mais pedras não vence.",
        ],
        controls: [
            "Clique em um cruzamento para pôr a pedra.",
            "No teclado, use as **setas** e **Espaço**.",
            "Na troca de cores, use os botões ou aperte **P** para as pretas, **B** para as brancas e **D** para pôr mais duas pedras.",
            "O ponto vermelho mostra a última pedra.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { GomokuScreen(store: store) }
    public static func makeArtwork() -> some View { GomokuArtwork() }
}

private struct GomokuScreen: View {
    @State private var session: GameSession<GomokuRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: GomokuModule.info.id, store: store,
            computer: .players(pause: .milliseconds(450)) { state, _ in
                guard case .computer(let level) = state.opponent, let seat = state.computerSeat else { return [:] }
                return [seat: GomokuComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            GomokuModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in GomokuTable(state: state, session: session).id(session.match?.seed) },
            optionsForm: { GomokuOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: session.state?.computerSeat.map { Seat(1 - $0.index) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: GomokuRules.State, _ new: GomokuRules.State) -> Cue? {
        new.board.count > old.board.count ? .stone : .turn
    }

    private func caption(_ state: GomokuState) -> String {
        guard let seat = state.seatToMove else { return "Fim de jogo" }
        if let opening = GomokuText.opening(state) { return opening }
        let color = state.colorToMove.name.lowercased()
        if state.computerSeat == nil { return "Vez das \(color)" }
        return seat == state.humanSeat ? "Sua vez, com as \(color)" : RoomNames.opponentTurn
    }

    private func result(_ state: GomokuState, _: GameOutcome) -> GameResult {
        guard case .line(let color) = state.ending else {
            return GameResult("Empate", "O tabuleiro encheu e ninguém fechou uma linha.", symbol: "equal.circle.fill")
        }
        let winner = state.seat(of: color)
        if state.computerSeat == nil {
            return GameResult("Vitória das \(color.name.lowercased())",
                              "\(GomokuText.seat(winner, state)) alinhou cinco pedras.", symbol: "crown.fill")
        }
        return winner == state.humanSeat
            ? GameResult("Você venceu", "Você alinhou cinco pedras.", symbol: "crown.fill")
            : GameResult("Você perdeu", "\(RoomNames.opponent ?? "O computador") alinhou cinco pedras.", symbol: "flag.fill")
    }
}

struct GomokuOptionsForm: View {
    @Binding var options: GomokuRules.Options

    var body: some View {
        Picker("Abertura", selection: $options.opening) {
            ForEach(GomokuRules.Opening.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Toggle("Exatamente cinco", isOn: $options.exactlyFive)
        OpponentPicker($options.opponent)
        if options.opponent.level != nil {
            Picker("Quem começa", selection: $options.starter) {
                ForEach(GomokuRules.Starter.allCases, id: \.self) {
                    Text($0 == .computer && RoomCenter.shared.isActive ? "Quem entrar" : $0.name).tag($0)
                }
            }
        }
    }
}
