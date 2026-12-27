import ChimeKit
import PoquerRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum PoquerModule: GameModule {
    public static let info = GameInfo(
        id: "poquer",
        title: "Pôquer",
        tagline: "Texas hold'em: aposte, blefe e fique com todas as fichas.",
        family: .cards,
        rules: [
            "Cada um recebe duas cartas fechadas, e cinco comuns viram na mesa: três, depois uma, depois outra. Vale a melhor combinação de **cinco cartas** entre as suas e as da mesa. As fichas são de brincadeira.",
            "Da mais fraca à mais forte: carta alta, **par**, **dois pares**, **trinca**, **sequência**, **flush** (cinco do mesmo naipe), **full house** (trinca e par), **quadra** e **straight flush**.",
            "Os dois à esquerda do **botão** (D) começam pondo o small e o big blind. Entre só dois, o botão põe o small.",
            "Há apostas antes de virar as cartas e depois de cada virada. Na sua vez, **passe**, se ninguém apostou, **pague**, **aumente** ou **desista**. Um aumento é pelo menos do tamanho do anterior.",
            "Se todos desistem, quem sobra leva o pote sem mostrar as cartas. Se dois ou mais chegam ao fim, todos mostram, e iguais dividem.",
            "Quem não tem fichas para pagar pode pôr **tudo** e disputa só até onde pagou. O resto forma outro pote.",
            "Os **blinds** sobem com o tempo. Quem fica sem fichas sai, e o último que sobra vence.",
            "Tipo de aposta, fichas, ritmo dos blinds e ante estão nas opções de novo jogo.",
        ],
        controls: [
            "Use os botões embaixo. **−**, **+**, **½ pote**, **Pote** e **Tudo** escolhem o valor antes de apostar.",
            "Teclado: **Espaço** ou **P** passa ou paga, **A** aposta ou aumenta e **D** desiste.",
            "**← →** mudam o valor aos poucos e **↑ ↓** mais depressa. **1** é meio pote, **2** é o pote e **3** é tudo.",
            "**Return** começa a próxima mão.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { PoquerScreen(store: store) }
    public static func makeArtwork() -> some View { PoquerArtwork() }
}

private struct PoquerScreen: View {
    @State private var session: GameSession<PoquerRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: PoquerModule.info.id, store: store,
            computer: .players(pause: .milliseconds(850)) { state, _ in
                let player = PoquerComputer(level: state.options.level)
                return Dictionary(uniqueKeysWithValues: (1..<state.seatCount).map {
                    (Seat($0), player as any ComputerPlayer<PoquerRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            PoquerModule.info, session: session, backdrop: Theme.felt,
            caption: caption,
            result: result,
            board: { state in
                PoquerTableView(state: state, canAct: session.acceptsInput) { session.play($0) }
                    .id(session.match?.seed)
            },
            optionsForm: { PoquerOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista.
    private func cue(_ old: PoquerRules.State, _ new: PoquerRules.State) -> Cue? {
        if new.handNumber != old.handNumber { return .shuffle }
        if new.isOver, !old.isOver { return new.players[0].won > 0 ? .complete(step: 3) : .slide }
        if new.board.count > old.board.count { return .card }
        return switch new.events.last?.action {
        case .fold: .slide
        case .check: .select
        default: .place
        }
    }

    private func caption(_ state: PoquerRules.State) -> String {
        "Mão \(state.handNumber) · Blinds \(tally(state.bigBlind / 2)) e \(tally(state.bigBlind))" + (state.ante > 0 ? " · Ante \(tally(state.ante))" : "")
    }

    private func result(_ state: PoquerRules.State, _ outcome: GameOutcome) -> GameResult {
        let hands = quantity(state.handNumber, "mão", "mãos")
        if state.leaders == [0] { return GameResult("Você venceu", "Ficou com todas as fichas em \(hands).", symbol: "crown.fill") }
        let best = state.leaders[0], left = state.players.count { $0.chips > 0 }
        return left == 1
            ? GameResult("\(state.name(best)) venceu", "Ficou com todas as fichas em \(hands).", symbol: "flag.fill")
            : GameResult("Suas fichas acabaram", "Você ficou em \(left + 1)º lugar, na mão \(state.handNumber).", symbol: "flag.fill")
    }
}
