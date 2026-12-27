import BlackjackRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum BlackjackModule: GameModule {
    public static let info = GameInfo(
        id: "blackjack",
        title: "Blackjack",
        tagline: "Chegue a 21 sem estourar e saia da mesa com mais fichas.",
        family: .cards,
        rules: [
            "Faça mais pontos que a **banca** sem passar de **21**. Figuras valem 10, o ás vale 1 ou 11 e as outras, o próprio número. As fichas são de brincadeira.",
            "Cada um aposta de 10 a 500 e recebe duas cartas abertas. Um **ás com uma carta de dez** é blackjack e paga 3 para 2. Qualquer outra vitória paga o que se apostou, e empate devolve a aposta.",
            "Na sua vez, **peça** cartas até ficar satisfeito e **pare**. Quem passa de 21 estoura e perde na hora.",
            "**Dobrar** põe outra aposta igual e dá só mais uma carta. **Dividir** um par faz dele duas mãos, cada uma com a sua aposta. Ases divididos recebem uma carta cada um. **Desistir**, antes de pedir, custa metade.",
            "A banca não escolhe: pede até 17 e para. Uma das cartas dela fica fechada, e se ela tem blackjack a rodada acaba ali.",
            "Se a banca mostra um ás, há o **seguro**: custa metade da aposta e paga 2 para 1 se ela tiver blackjack.",
            "Todos começam com 1000 fichas e jogam contra a banca. Ganha a partida **quem tiver mais fichas** depois da última rodada, e quem fica sem fichas sai. Sozinho, ganha quem sai com mais do que trouxe.",
            "Número de rodadas, baralhos, quanto paga um blackjack e as outras regras em que os cassinos divergem estão nas opções de novo jogo.",
        ],
        controls: [
            "Escolha a aposta com **−**, **+** e **+100** e clique em **Apostar**.",
            "Na sua vez, use os botões embaixo. Clicar no sapato, no canto de cima, também pede uma carta.",
            "Teclado: **← →** mudam a aposta de 10 em 10 e **↑ ↓** de 100 em 100. **Return** aposta e começa a próxima rodada.",
            "**P** pede, **F** para, **D** dobra, **V** divide e **X** desiste. No seguro, **S** aceita e **N** recusa.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { BlackjackScreen(store: store) }
    public static func makeArtwork() -> some View { BlackjackArtwork() }
}

private struct BlackjackScreen: View {
    @State private var session: GameSession<BlackjackRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: BlackjackModule.info.id, store: store,
            computer: .players(pause: .milliseconds(650)) { state, _ in
                let player = BlackjackComputer(level: state.options.level)
                return Dictionary(uniqueKeysWithValues: (1..<max(1, state.seatCount)).map {
                    (Seat($0), player as any ComputerPlayer<BlackjackRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            BlackjackModule.info, session: session, backdrop: Theme.felt,
            caption: caption,
            result: result,
            board: { state in
                BlackjackTableView(state: state, canAct: session.acceptsInput) { session.play($0) }
                    .id(session.match?.seed)
            },
            optionsForm: { BlackjackOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista.
    private func cue(_ old: BlackjackRules.State, _ new: BlackjackRules.State) -> Cue? {
        if new.roundNumber != old.roundNumber { return new.isFreshShoe ? .shuffle : .slide }
        if new.phase == .over, old.phase != .over {
            let net = new.players[0].net
            return net > 0 ? .complete(step: 3) : net < 0 ? .lift : .card
        }
        if new.shoe.count < old.shoe.count { return .card }
        return old.phase == .bet || old.phase == .insurance ? .place : .select
    }

    private func caption(_ state: BlackjackRules.State) -> String {
        "Rodada \(state.roundNumber) de \(state.options.rounds) · Você tem \(chips(state.players[0].chips))"
    }

    private func result(_ state: BlackjackRules.State, _ outcome: GameOutcome) -> GameResult {
        let mine = state.total(0), rounds = quantity(state.roundNumber, "rodada", "rodadas")
        if state.seatCount == 1 {
            let change = mine - BlackjackOptions.startingChips
            if change > 0 { return GameResult("Você ganhou da banca", "Saiu com \(chips(mine)), \(tally(change)) a mais do que trouxe.", symbol: "crown.fill") }
            if change == 0 { return GameResult("Ficou tudo igual", "Saiu com as mesmas \(chips(mine)) que trouxe.", symbol: "equal.circle.fill") }
            return mine < BlackjackOptions.minBet
                ? GameResult("Suas fichas acabaram", "A banca levou tudo em \(rounds).", symbol: "flag.fill")
                : GameResult("A banca ganhou", "Você saiu com \(chips(mine)), \(tally(-change)) a menos do que trouxe.", symbol: "flag.fill")
        }
        let leaders = state.leaders
        if leaders == [0] { return GameResult("Você venceu", "Ficou com \(chips(mine)) depois de \(rounds).", symbol: "crown.fill") }
        if leaders.contains(0) { return GameResult("Empate na frente", "Você dividiu a vitória, com \(chips(mine)).", symbol: "crown.fill") }
        let best = state.total(leaders[0]), name = state.name(leaders[0])
        return mine < BlackjackOptions.minBet
            ? GameResult("Suas fichas acabaram", "\(name) está na frente, com \(chips(best)).", symbol: "flag.fill")
            : GameResult("\(name) venceu", "Terminou com \(chips(best)), e você com \(tally(mine)).", symbol: "flag.fill")
    }
}
