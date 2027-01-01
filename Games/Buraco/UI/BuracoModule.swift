import BuracoRules
import CardCore
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum BuracoModule: GameModule {
    public static let info = GameInfo(
        id: "buraco",
        title: "Buraco",
        tagline: "Monte canastras, pegue o morto e bata antes dos adversários.",
        family: .cards,
        rules: [
            "Jogam dois baralhos. Cada um recebe 11 cartas (ou o número da mesa) e há dois **mortos** de 11. Ganha quem somar os pontos combinados.",
            "Na sua vez, **compre** uma carta do monte ou **leve o lixo** inteiro, baixe o que quiser e termine **descartando** uma carta.",
            "**Sequência**: três ou mais cartas seguidas do mesmo naipe. O ás vale antes do 2 ou depois do rei.",
            "**Trinca**: três ou mais cartas do mesmo valor. Na variante Fechado valem trincas de qualquer valor.",
            "O 2 e o curinga do baralho servem de **curinga**, no máximo um por jogo. Na mesa, ele tem contorno roxo, e a etiqueta diz a carta que ele substitui: **2 = 8♥**. O 2 pode virar carta comum quando a sequência do naipe dele chega ao lugar.",
            "**Canastra** é um jogo de sete ou mais cartas: **suja** (com curinga) vale 100, **limpa** vale 200, limpa de 13 vale **500** e de ás a ás, **1000**.",
            "No **lixo fechado** (o padrão), só se vê a carta de cima, e quem leva precisa usá-la na hora, em um jogo novo ou já baixado. Em **Só o 2 de curinga**, ela só entra em um jogo já baixado junto com outra carta da mão. No aberto, leva-se sem condição.",
            "Quem fica sem cartas pega o **morto** e continua. Se o monte acabar, um morto que ninguém pegou vira monte; sem ele, a rodada termina.",
            "**Bater** é ficar sem cartas depois do morto, tendo na mesa a canastra exigida. No padrão, limpa ou suja, sem precisar descartar a última. Até lá, fique com ao menos duas cartas.",
            "Fim da rodada: somam-se as cartas baixadas (ás 15, 8 ao rei 10, 3 ao 7 valem 5, 2 vale 10, curinga do baralho 20), as canastras e 100 da batida. Descontam-se as cartas na mão e 100 se só o outro lado pegou o morto.",
            "Estes são os valores do Fechado. As outras variantes e as **regras da casa**, em Novo jogo, mudam trincas, lixo, curingas, batida, morto e pontos. **Guardar como minhas regras** põe o seu jeito de jogar na lista de variantes.",
        ],
        controls: [
            "Clique no monte para comprar. Clique nas cartas da mão para selecionar.",
            "Clique no lixo para levá-lo. No lixo fechado, selecione as cartas da mão que vão com a de cima, antes ou depois do clique, e clique no jogo que recebe ou no **+**. Outro clique no lixo, sem nada selecionado, desiste.",
            "Depois de comprar, clique no lixo (ou arraste uma carta até ele) para descartar.",
            "**Baixar**: botão, ou arraste até a sua área. Para aumentar um jogo, clique nele ou arraste até ele. Se as cartas servem em mais de um lugar, os possíveis ficam realçados e você escolhe: um jogo, ou o **+** para um novo.",
            "Quando a **primeira baixada** pede um mínimo, monte um jogo de cada vez: ele fica tracejado, com a soma à vista. Um clique em um jogo montado o desfaz. **Levar o lixo** ou **Baixar os jogos** confirma, e **Cancelar** devolve tudo.",
            "**Ver jogos** (ou **V**) mostra de perto os jogos dos dois lados. Um clique em um jogo do adversário também, ou em um seu sem nada selecionado.",
            "Teclado: **← →** movem o cursor, **Espaço** seleciona, **C** compra, **L** leva o lixo, **B** baixa, **D** descarta.",
            "**1 a 9** põem a seleção no jogo com esse número, **N** baixa um jogo novo, **Esc** limpa a seleção e depois cancela a montagem. **Return** confirma a montagem e começa a próxima rodada.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { BuracoScreen(store: store) }
    public static func makeArtwork() -> some View { BuracoArtwork() }
}

private struct BuracoScreen: View {
    @State private var session: GameSession<BuracoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)
    @State private var houseRules: HouseRules?

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: BuracoModule.info.id, store: store,
            computer: .players(pause: .milliseconds(650)) { state, _ in
                let level = state.options.level
                return Dictionary(uniqueKeysWithValues: (1..<state.options.seatCount).map {
                    (Seat($0), BuracoComputer(level: level) as any ComputerPlayer<BuracoRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            BuracoModule.info, session: session, backdrop: Theme.felt,
            caption: caption,
            result: result,
            board: { state in
                BuracoTableView(state: state, canAct: session.acceptsInput) { session.play($0) }
                    // Outra partida recomeça a seleção e devolve o foco ao teclado.
                    .id(session.match?.seed)
            },
            optionsForm: { options in
                BuracoOptionsForm(options: options, houseRules: $houseRules)
            })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: BuracoRules.State, _ new: BuracoRules.State) -> Cue? {
        if new.handNumber != old.handNumber { return .shuffle }
        if new.results.count > old.results.count, let teams = new.results.last?.teams {
            return .complete(step: teams[0].total > teams[1].total ? 4 : 0)
        }
        func canastras(_ state: BuracoRules.State) -> Int { state.melds.joined().count { $0.isCanastra } }
        if canastras(new) > canastras(old) { return .complete(step: 2) }
        if new.pile.count > old.pile.count { return .card }
        if new.pile.count < old.pile.count { return .shuffle }
        return new.stock.count < old.stock.count ? .slide : .card
    }

    private func caption(_ state: BuracoRules.State) -> String {
        let names = BuracoNames(state.options)
        let score = "\(names.team(0)) \(tally(state.scores[0])) × \(tally(state.scores[1])) \(names.team(1))"
        let turn = if state.phase == .over {
            state.isMatchOver ? "Fim da partida" : "Fim da rodada"
        } else {
            names.turn(of: state.turn)
        }
        // Em uma janela estreita o fim é cortado: a vez vem primeiro.
        return "\(turn) · \(score) · Rodada \(state.handNumber)"
    }

    private func result(_ state: BuracoRules.State, _: GameOutcome) -> GameResult {
        let score = "Placar final: \(tally(state.scores[0])) a \(tally(state.scores[1]))."
        let isPairs = state.options.table == .pairs
        return switch state.winner {
        case 0: GameResult(isPairs ? "Vocês venceram" : "Você venceu", score, symbol: "crown.fill")
        case 1: GameResult(isPairs ? "Vocês perderam" : "Você perdeu", score, symbol: "flag.fill")
        default: GameResult("Empate", score, symbol: "equal.circle.fill")
        }
    }
}
