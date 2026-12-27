import ChimeKit
import EmporioRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum EmporioModule: GameModule {
    public static let info = GameInfo(
        id: "emporio",
        title: "Empório",
        tagline: "Junte mercadorias, encha a prateleira e faça a fama do seu secos e molhados.",
        family: .board,
        rules: [
            "Na sua vez, faça **uma coisa**: levar mercadorias, comprar um produto ou fazer uma encomenda.",
            "**Levar:** três mercadorias diferentes, ou duas iguais se houver quatro ou mais na pilha.",
            "**Comprar:** um produto do centro ou das suas encomendas. Cada produto na prateleira **rende uma mercadoria de desconto** em toda compra, para sempre.",
            "**Encomendar:** guarde um produto (até três) e ganhe um **vale**, que vale por qualquer mercadoria.",
            "No máximo **dez mercadorias** no fim da vez: o que passar volta para a mesa.",
            "Um **freguês ilustre** aparece sozinho para quem tem os produtos que ele procura e vale **\(EmporioGuest.fame) de fama**.",
            "A partida acaba no fim da rodada em que alguém chega à **meta** (12, 16 ou 20). No empate, ganha quem tem **menos produtos**.",
        ],
        controls: [
            "**Clique** nas pilhas para montar a escolha (de novo na mesma leva duas), clique na escolha para devolver e confirme em **Levar**.",
            "**Clique** num produto para Comprar ou Encomendar. Num monte, para encomendar sem ver.",
            "Passe o mouse sobre um produto para ver o que falta e quanto você pagaria.",
            "No teclado: **setas** e **Tab** percorrem a mesa, **1** a **5** escolhem café, cacau, mel, mate e castanha (**6** devolve um vale). **Return** ou **Espaço** juntam a pilha marcada e, nela já escolhida, confirmam (**Espaço** leva antes duas iguais, se puder), **E** encomenda e **Esc** desiste.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { EmporioScreen(store: store) }
    public static func makeArtwork() -> some View { EmporioArtwork() }
}

/// Os lugares 1 a 3 são do computador ou, em uma sala, de quem entrou.
@MainActor var emporioSeats: [String] { RoomNames.atTable(["Você", "Dona Cida", "Seu Juca", "Bia"]) }

private struct EmporioScreen: View {
    @State private var session: GameSession<EmporioRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.line)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: EmporioModule.info.id, store: store,
            computer: .players(pause: .milliseconds(800)) { state, _ in
                Dictionary(uniqueKeysWithValues: (1..<state.options.players).map {
                    (Seat($0), EmporioComputer(level: state.options.level))
                })
            }))
    }

    var body: some View {
        GameScaffold(
            EmporioModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                GeometryReader { proxy in
                    EmporioBoard(state: state, session: session,
                                 layout: EmporioLayout(size: proxy.size, players: state.options.players))
                }
                .id(session.match?.seed)
            },
            optionsForm: { EmporioOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: EmporioRules.State, _ new: EmporioRules.State) -> Cue? {
        let seat = old.seen(by: 0).turn
        guard let played = new.lastPlayed[seat] else { return nil }
        if played.guest != nil { return .complete(step: 5) }
        return switch played.move {
        case .take: .stone
        case .buy: .complete(step: 1)
        case .order, .orderTop: .card
        case .pass: nil
        }
    }

    private func caption(_ state: EmporioState) -> String {
        if state.isOver { return "Fim de jogo" }
        let table = state.seen(by: 0)
        let tail = "Rodada \(table.round) · meta \(table.goal)"
        return table.turn == 0 ? "Sua vez · \(tail)"
            : "Vez de \(emporioSeats[table.turn]) · \(tail)" + (RoomNames.name(table.turn) == nil ? " · \(state.options.level.name)" : "")
    }

    private func result(_ state: EmporioState, _: GameOutcome) -> GameResult {
        let winners = state.winners ?? []
        let table = state.seen(by: 0)
        let mine = "Sua fama: \(table.shops[0].fame)"
        if winners == [0] { return GameResult("Você venceu", mine + tieNote(state), symbol: "crown.fill") }
        if winners.count > 1 {
            return GameResult(winners.contains(0) ? "Vitória dividida" : "Dividiram", mine, symbol: "equal.circle.fill")
        }
        let name = winners.first.map { emporioSeats[$0] } ?? ""
        return GameResult("\(name) venceu", mine + tieNote(state), symbol: "flag.fill")
    }
}

/// Se a fama empatou e os produtos decidiram.
func tieNote(_ state: EmporioState) -> String {
    let shops = state.seen(by: 0).shops
    guard let best = shops.map(\.fame).max(), let winners = state.winners,
          shops.filter({ $0.fame == best }).count > winners.count else { return "" }
    return " · no desempate"
}
