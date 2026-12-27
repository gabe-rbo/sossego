import ChimeKit
import CorreioRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum CorreioModule: GameModule {
    public static let info = GameInfo(
        id: "correio",
        title: "Correio Elegante",
        tagline: "Descubra quem guarda qual carta e proteja o seu amor secreto.",
        family: .cards,
        rules: [
            "Cada um guarda **uma carta**. Na sua vez, compre outra, jogue uma das duas e faça o que ela manda. Uma carta sai escondida no começo.",
            "Vence a rodada quem ficar por último ou, quando o monte acaba, quem tiver a **carta mais alta**. No empate, conta a soma do que cada um já jogou.",
            "**1 Fofoqueira** (5 cartas): chute a carta de alguém, menos Fofoqueira. Se acertar, a pessoa sai. **2 Vizinho** (2): espie a carta de alguém.",
            "**3 Valentão** (2): compare com alguém; a menor sai. **4 Madrinha** (2): ninguém mexe com você até a sua próxima vez.",
            "**5 Pé de Valsa** (2): alguém, ou você, larga a carta e compra outra. **6 Carteiro** (1): troque de carta com alguém.",
            "**7 Noiva** (1): se estiver na mão com 5 ou 6, é ela que precisa ser jogada. **8 Amor Secreto** (1): se sair da sua mão, você está fora.",
            "Se todos estiverem protegidos, a carta não faz nada, a não ser o Pé de Valsa, que fica com você.",
            "Quem vence a rodada ganha um coração e começa a próxima. Em Novo jogo você escolhe quantos corações levam a partida.",
            "Com dois jogadores, outras três cartas saem à vista no começo.",
        ],
        controls: [
            "Clique em uma das suas cartas, depois em quem ela atinge e, com a Fofoqueira, no seu chute.",
            "Teclado: **1** ou **2** escolhe a carta, **1 a 3** a pessoa (**0** é você), **2 a 8** o chute, **Esc** volta e **Espaço** começa a próxima rodada.",
            "Ao lado, a lista mostra o que cada carta faz e quantas ainda não apareceram.",
            "Um olho marca uma carta que você já viu e que continua lá.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { CorreioScreen(store: store) }
    public static func makeArtwork() -> some View { CorreioArtwork() }
}

private struct CorreioScreen: View {
    @State private var session: GameSession<CorreioRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: CorreioModule.info.id, store: store,
            computer: .players(pause: .milliseconds(1500)) { state, options in
                // Entre as rodadas quem decide é a pessoa.
                guard state.phase == .play else { return [:] }
                return Dictionary(uniqueKeysWithValues: (1..<options.players).map {
                    (Seat($0), CorreioComputer(level: options.level) as any ComputerPlayer<CorreioRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            CorreioModule.info, session: session, backdrop: CorreioStyle.backdrop,
            caption: caption, result: result,
            board: { state in
                CorreioTableView(
                    state: state, canPlay: session.acceptsInput && CorreioRules.seatToMove(in: state) == Seat(0),
                    play: { session.play($0) })
                    .id(session.match?.seed)
            },
            optionsForm: { CorreioOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: CorreioRules.State, _ new: CorreioRules.State) -> Cue? {
        if new.round != old.round { return .shuffle }
        if new.phase == .roundOver, old.phase == .play { return .complete(step: new.roundWinners.contains(0) ? 4 : 0) }
        let isOut = new.log.dropFirst(old.log.count).contains { if case .out = $0 { true } else { false } }
        return isOut ? .capture : .card
    }

    private func caption(_ state: CorreioRules.State) -> String {
        switch state.phase {
        case .over: "Fim da partida"
        case .roundOver: "Fim da rodada \(state.round)"
        case .play: "Rodada \(state.round) · " + (state.turn == 0 ? "Sua vez" : "Vez de \(name(state.turn))")
        }
    }

    private func result(_ state: CorreioRules.State, _: GameOutcome) -> GameResult {
        let most = state.wins.max()!, winners = state.wins.indices.filter { state.wins[$0] == most }
        let score = state.wins.indices.map { "\(name($0)) \(state.wins[$0])" }.joined(separator: ", ")
        if winners == [0] { return GameResult("Você venceu", "\(score).", symbol: "heart.fill") }
        return winners.count > 1
            ? GameResult("Empate", "\(score).", symbol: "equal.circle.fill")
            : GameResult("\(name(winners[0])) venceu", "\(score).", symbol: "flag.fill")
    }
}

private struct CorreioOptionsForm: View {
    @Binding var options: CorreioOptions

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(Array(CorreioOptions.playerRange), id: \.self) { Text("\($0)").tag($0) }
        }
        LevelPicker($options.level)
        Picker("Partida", selection: $options.length) {
            ForEach(CorreioOptions.Length.allCases, id: \.self) { length in
                Text(title(length)).tag(length)
            }
        }
        Toggle("No empate, conta a soma do que jogou", isOn: $options.breaksTies)
        if options.players == 2 { Toggle("Três cartas saem à vista", isOn: $options.opensThree) }
    }

    private func title(_ length: CorreioOptions.Length) -> String {
        var sample = options
        sample.length = length
        let name = switch length {
        case .single: "Uma rodada"
        case .short: "Curta"
        case .long: "Longa"
        }
        return length == .single ? name : "\(name), \(sample.goal) corações"
    }
}
