import ChimeKit
import MauMauRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum MauMauModule: GameModule {
    public static let info = GameInfo(
        id: "mau-mau",
        title: "Mau-mau",
        tagline: "Livre-se das cartas antes dos outros, e não esqueça de avisar.",
        family: .cards,
        rules: [
            "Ganha a rodada quem ficar **sem cartas** primeiro. Cada um começa com sete, tiradas de dois baralhos.",
            "Na sua vez, jogue uma carta do mesmo **naipe** ou do mesmo **valor** da que está na mesa. Sem nenhuma que sirva, ou se preferir, compre uma: se ela servir, pode sair na hora.",
            "O **valete** cai sobre qualquer carta, e quem joga escolhe o naipe que o próximo segue.",
            "O **7** faz o próximo comprar duas e perder a vez. Ele pode responder com outro 7, e a conta passa adiante, maior.",
            "O **ás** pula o próximo, a **dama** inverte o sentido da mesa e o **9** faz o jogador anterior comprar uma. Entre dois, a dama também devolve a vez a quem jogou.",
            "Antes de jogar a **penúltima carta**, avise: **mau-mau!** Quem esquece compra duas.",
            "Quem sobra com cartas perde os pontos delas: o ás vale 15, figuras valem 10, o curinga vale 20 e as outras, o próprio número. Todos começam com 100, quem zera sai, e ganha **o último que sobrar**. Se você sair, a partida termina ali.",
            "O efeito de cada carta, valete sobre valete, curingas, baralho do 7 ao ás, número de cartas e as outras regras em que as mesas divergem estão nas opções de novo jogo.",
        ],
        controls: [
            "Clique em uma carta para jogá-la ou arraste até a mesa. As que não podem sair ficam escuras.",
            "Depois de escolher um valete ou curinga, clique no naipe.",
            "Clique no monte para comprar. Com duas cartas na mão aparece o botão **Mau-mau!**: marque antes de jogar.",
            "Teclado: **← →** escolhem a carta e **Espaço** joga, **C** compra, **P** passa, **M** avisa, **1 2 3 4** escolhem paus, ouros, copas e espadas, e **Return** começa a próxima rodada.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { MauMauScreen(store: store) }
    public static func makeArtwork() -> some View { MauMauArtwork() }
}

private struct MauMauScreen: View {
    @State private var session: GameSession<MauMauRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: MauMauModule.info.id, store: store,
            computer: .players(pause: .milliseconds(850)) { state, _ in
                let player = MauMauComputer(level: state.options.level)
                return Dictionary(uniqueKeysWithValues: (1..<state.seatCount).map {
                    (Seat($0), player as any ComputerPlayer<MauMauRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            MauMauModule.info, session: session, backdrop: Theme.felt,
            caption: caption,
            result: result,
            board: { state in
                MauMauTableView(state: state, canAct: session.acceptsInput) { session.play($0) }
                    .id(session.match?.seed)
            },
            optionsForm: { MauMauOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que todos viram.
    private func cue(_ old: MauMauRules.State, _ new: MauMauRules.State) -> Cue? {
        if new.roundNumber != old.roundNumber { return .shuffle }
        if let result = new.result, old.result == nil { return .complete(step: result.winner == 0 ? 4 : 0) }
        for event in new.events {
            if case .played = event { return .card }
            if case .drew(_, let count) = event { return count > 1 ? .lift : .slide }
        }
        return nil
    }

    private func caption(_ state: MauMauRules.State) -> String {
        let moment = if state.phase == .over {
            state.isMatchOver ? "Fim da partida" : "Fim da rodada"
        } else {
            state.turn == 0 ? "Sua vez" : "Vez de \(state.name(state.turn))"
        }
        guard state.options.length != .oneRound else { return moment }
        return "\(state.roundNumber)ª rodada · Você tem \(quantity(state.points[0], "ponto", "pontos")) · \(moment)"
    }

    private func result(_ state: MauMauRules.State, _: GameOutcome) -> GameResult {
        let winner = state.leaders[0]
        if state.options.length == .oneRound {
            return winner == 0
                ? GameResult("Você venceu", "Ficou sem cartas primeiro.", symbol: "crown.fill")
                : GameResult("\(state.name(winner)) venceu", "Você ficou com \(quantity(state.hands[0].count, "carta", "cartas")).", symbol: "flag.fill")
        }
        let rounds = state.roundNumber == 1 ? "uma rodada" : "\(state.roundNumber) rodadas"
        if state.isAlive(0), state.aliveCount == 1 {
            return GameResult("Você venceu", "Sobrou só você depois de \(rounds), com \(quantity(state.points[0], "ponto", "pontos")).", symbol: "crown.fill")
        }
        if state.aliveCount == 1 {
            return GameResult("\(state.name(winner)) venceu", "Ficou com \(quantity(state.points[winner], "ponto", "pontos")) depois de \(rounds).", symbol: "flag.fill")
        }
        return GameResult("Você saiu da partida", "Seus pontos acabaram depois de \(rounds).", symbol: "flag.fill")
    }
}
