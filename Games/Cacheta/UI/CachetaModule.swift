import CachetaRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum CachetaModule: GameModule {
    public static let info = GameInfo(
        id: "cacheta",
        title: "Cacheta",
        tagline: "Nove cartas, três jogos e um curinga que muda a cada rodada.",
        family: .cards,
        rules: [
            "Forme **três jogos** com suas nove cartas e **bata** antes dos outros. Cada um joga por si, com dois baralhos.",
            "Um jogo é uma **sequência** de três ou mais cartas do mesmo naipe, ou uma **trinca** (ou quadra) do mesmo valor em naipes diferentes. O ás vem antes do 2 ou depois do rei.",
            "Na sua vez, compre do **monte** ou pegue a carta de cima do **lixo**, e depois descarte uma. A que você acabou de pegar do lixo não pode voltar na mesma jogada.",
            "A **vira** diz qual é o **curinga**: a carta de valor seguinte, da mesma cor. Cada jogo aceita um curinga. Se ele passar pelo lixo, vale só como a carta que é.",
            "Se a carta que alguém descartou completa sua mão, você pode **bater fora da vez**. Havendo mais de um, vale a ordem da mesa.",
            "Quem bate tira **1 ponto** de cada um dos outros, ou **2** se encaixou as dez cartas, sem sobrar nenhuma. Se o monte acabar, ninguém perde ponto.",
            "Todos começam com 10 pontos. Quem zera sai, e ganha **o último que sobrar**. Se você sair, a partida termina ali.",
            "Com **direito a correr**, quem não gostou da mão pode sair antes da rodada e perder só 1 ponto. Quem fica e não bate perde 2, ou 3 se a batida for com dez cartas. Com um ponto só, não dá para correr.",
            "Número de jogadores, pontos, tipo de curinga, coringas do baralho, trinca com naipe repetido e as outras regras em que as mesas divergem estão nas opções de novo jogo.",
        ],
        controls: [
            "Clique no monte ou no lixo para comprar, ou arraste a carta até a mão.",
            "Clique em uma carta para levantá-la e de novo para descartar, ou arraste até o lixo.",
            "O botão à direita arruma a mão por naipe, por valor ou com os jogos prontos primeiro.",
            "Teclado: **M** compra do monte, **L** pega do lixo, **← →** e **Espaço** escolhem a carta, **Return** descarta ou começa a próxima rodada, **B** bate, **P** deixa passar, **F** fica e **C** corre.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { CachetaScreen(store: store) }
    public static func makeArtwork() -> some View { CachetaArtwork() }
}

private struct CachetaScreen: View {
    @State private var session: GameSession<CachetaRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: CachetaModule.info.id, store: store,
            computer: .players(pause: .milliseconds(700)) { state, _ in
                let player = CachetaComputer(level: state.options.level)
                return Dictionary(uniqueKeysWithValues: (1..<state.seatCount).map {
                    (Seat($0), player as any ComputerPlayer<CachetaRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            CachetaModule.info, session: session, backdrop: Theme.felt,
            caption: caption,
            result: result,
            board: { state in
                CachetaTableView(state: state, canAct: session.acceptsInput) { session.play($0) }
                    .id(session.match?.seed)
            },
            optionsForm: { CachetaOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: CachetaRules.State, _ new: CachetaRules.State) -> Cue? {
        if new.handNumber != old.handNumber { return .shuffle }
        if let result = new.result, old.result == nil { return .complete(step: result.winner == 0 ? 4 : 0) }
        if new.pile.count > old.pile.count { return .card }
        if new.stock.count < old.stock.count { return .slide }
        return new.pile.count < old.pile.count ? .lift : nil
    }

    private func caption(_ state: CachetaRules.State) -> String {
        let moment = if state.phase == .over {
            state.isMatchOver ? "Fim da partida" : "Fim da rodada"
        } else {
            CachetaRules.seatToMove(in: state).map { state.names.turn($0.index) } ?? ""
        }
        return "\(state.handNumber)ª rodada · Você tem \(points(state.lives[0])) · \(moment)"
    }

    private func result(_ state: CachetaRules.State, _: GameOutcome) -> GameResult {
        let rounds = state.handNumber == 1 ? "uma rodada" : "\(state.handNumber) rodadas"
        let last = state.lives.indices.filter(state.isAlive)
        if last.count == 1, last != [0], let name = RoomNames.name(last[0]) {
            return GameResult("\(name) venceu", "Ficou com \(points(state.lives[last[0]])) depois de \(rounds).", symbol: "flag.fill")
        }
        return state.isAlive(0)
            ? GameResult("Você venceu", "Sobrou só você depois de \(rounds), com \(points(state.lives[0])).", symbol: "crown.fill")
            : GameResult("Você saiu da partida", "Seus pontos acabaram depois de \(rounds).", symbol: "flag.fill")
    }
}
