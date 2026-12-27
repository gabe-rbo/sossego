import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import TropeadaRules

public enum TropeadaModule: GameModule {
    public static let info = GameInfo(
        id: "tropeada",
        title: "Tropeada",
        tagline: "Junte cargas, abra trilhas com a sua tropa de mulas e entregue as encomendas entre as vilas.",
        family: .board,
        rules: [
            "Na sua vez, faça **uma coisa**: pegar cartas, abrir uma trilha ou pedir encomendas.",
            "**Pegar:** duas cartas, das cinco abertas ou do monte. Uma **madrinha** aberta vale a vez inteira.",
            "**Abrir trilha:** pague cartas iguais, da carga dela, tantas quanto o comprimento. A trilha cinza aceita qualquer carga, desde que todas iguais. A madrinha vale por qualquer uma.",
            "Pontos das trilhas, pelo comprimento de 1 a 5: **1, 3, 5, 8 e 12**.",
            "**Pedir:** três encomendas; fique com pelo menos uma. No começo, pelo menos duas de quatro.",
            "Encomenda **cumprida** (as duas vilas ligadas pelas suas trilhas) soma os pontos; a não cumprida **tira**.",
            "Se ligado, a **maior tropeada** (o caminho seguido mais comprido) vale \(TropeadaTable.trailBonus) pontos.",
            "Com dois ou três tropeiros, abrir uma trilha dupla **fecha a outra**.",
            "Quando alguém fica com duas mulas ou menos, **todos jogam mais uma vez**.",
        ],
        controls: [
            "**Clique** numa carta aberta ou no monte para pegar.",
            "**Clique** numa trilha para escolhê-la, marque como pagar e confirme em **Abrir**. **Esc** desiste.",
            "Passe o mouse sobre uma trilha para ver o que falta, e sobre uma encomenda para achar as vilas.",
            "No teclado: **Tab** alterna entre mapa, cartas e encomendas e as **setas** percorrem. **1** a **5** pegam a carta aberta, **0** ou **M** tiram do monte, **E** pede encomendas, **Return** ou **Espaço** confirmam e **Esc** desiste (no fim, fecha o placar).",
            "Na escolha de encomendas, **1** a **4** marcam e **Return** confirma.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { TropeadaScreen(store: store) }
    public static func makeArtwork() -> some View { TropeadaArtwork() }
}

private struct TropeadaScreen: View {
    @State private var session: GameSession<TropeadaRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: TropeadaModule.info.id, store: store,
            computer: .players(pause: .milliseconds(600)) { state, _ in
                Dictionary(uniqueKeysWithValues: (1..<state.options.players).map {
                    (Seat($0), TropeadaComputer(level: state.options.level, hasTrailBonus: state.options.hasTrailBonus))
                })
            }))
    }

    var body: some View {
        GameScaffold(
            TropeadaModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                GeometryReader { proxy in
                    TropeadaBoard(state: state, session: session,
                                  layout: TropeadaLayout(size: proxy.size, players: state.options.players))
                }
                .id(session.match?.seed)
            },
            optionsForm: { TropeadaOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: TropeadaRules.State, _ new: TropeadaRules.State) -> Cue? {
        let seat = old.seen(by: 0).turn
        return switch new.lastPlayed[seat]?.deed {
        case .opened(let trail, _): .complete(step: TropeadaMap.trails[trail].length)
        case .drew: .card
        case .kept: .slide
        case .passed, nil: nil
        }
    }

    private func caption(_ state: TropeadaState) -> String {
        if state.isOver { return "Fim de jogo" }
        let table = state.seen(by: 0)
        let who = table.turn == 0 ? "Sua vez" : "Vez de \(tropeadaSeats[table.turn])"
        return "\(table.turnsLeft == nil ? "" : "Última volta · ")\(who)"
            + (RoomCenter.shared.isActive ? "" : " · \(state.options.level.name)")
    }

    private func result(_ state: TropeadaState, _: GameOutcome) -> GameResult {
        let winners = state.winners ?? [], scores = state.scores ?? []
        let mine = "Você fez \(quantity(scores.first?.total ?? 0, "ponto", "pontos"))"
        if winners == [0] { return GameResult("Você venceu", mine, symbol: "crown.fill") }
        if winners.count > 1 {
            return GameResult(winners.contains(0) ? "Vitória dividida" : "Dividiram", mine, symbol: "equal.circle.fill")
        }
        let seat = winners.first ?? 1
        return GameResult("\(tropeadaSeats[seat]) venceu", "\(mine) e \(tropeadaSeats[seat]), \(tally(scores[seat].total))",
                          symbol: "flag.fill")
    }
}
