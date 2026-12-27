import ChimeKit
import CopasRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum CopasModule: GameModule {
    public static let info = GameInfo(
        id: "copas",
        title: "Copas",
        tagline: "Fuja das copas e da dama de espadas, ou leve todas.",
        family: .cards,
        rules: [
            "Cada um por si, com **13 cartas**. Ganha quem tiver **menos pontos** quando alguém chegar a 100 (ou 50).",
            "Cada **copa** que você leva vale **1 ponto** e a **dama de espadas**, **13**.",
            "Antes de jogar, cada um passa **três cartas**: na primeira rodada à esquerda, na segunda à direita, na terceira em frente. Na quarta ninguém passa, e recomeça.",
            "O **dois de paus** abre a rodada. Siga o naipe de quem abriu; sem ele, jogue qualquer carta. A mais alta do naipe que abriu leva a vaza e abre a próxima. O ás é a maior.",
            "Na **primeira vaza** não vale jogar copas nem a dama, a não ser que você só tenha isso.",
            "Não se abre uma vaza com copas enquanto nenhuma copa tiver caído, a não ser que só restem copas na mão.",
            "**Acertar a lua**: quem leva todas as copas e a dama não soma nada, e os outros somam **26** cada um.",
            "Com o **valete de ouros**, quem o leva desconta **10 pontos**. Essa e as outras regras em que as mesas divergem estão nas opções de novo jogo.",
        ],
        controls: [
            "Clique em três cartas para escolher o que passar e confirme no botão.",
            "Na sua vez, clique em uma carta ou arraste até a mesa. As que não podem sair ficam escuras.",
            "Teclado: **← →** escolhem a carta, **Espaço** marca ou joga, e **Return** passa as cartas ou começa a próxima rodada.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { CopasScreen(store: store) }
    public static func makeArtwork() -> some View { CopasArtwork() }
}

private struct CopasScreen: View {
    @State private var session: GameSession<CopasRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: CopasModule.info.id, store: store,
            computer: .players(pause: .milliseconds(800)) { state, _ in
                let player = CopasComputer(level: state.options.level)
                return Dictionary(uniqueKeysWithValues: (1..<4).map { (Seat($0), player as any ComputerPlayer<CopasRules>) })
            }))
    }

    var body: some View {
        GameScaffold(
            CopasModule.info, session: session, backdrop: Theme.felt,
            caption: caption,
            result: result,
            board: { state in
                CopasTableView(state: state, canAct: session.acceptsInput) { session.play($0) }
                    .id(session.match?.seed)
            },
            optionsForm: { CopasOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: CopasRules.State, _ new: CopasRules.State) -> Cue? {
        if new.handNumber != old.handNumber { return .shuffle }
        if new.results.count > old.results.count { return .complete(step: new.results.last?.points[0] == 0 ? 4 : 0) }
        if old.phase == .pass { return new.phase != .pass || (new.passed[0] != nil && old.passed[0] == nil) ? .slide : nil }
        return .card
    }

    private func caption(_ state: CopasRules.State) -> String {
        let moment = switch state.phase {
        case .pass: "Troca de cartas"
        case .play: CopasNames.turns[state.turn]
        case .over: state.isMatchOver ? "Fim da partida" : "Fim da rodada"
        }
        return "\(state.handNumber)ª rodada · Você tem \(points(state.scores[0])) · \(moment)"
    }

    private func result(_ state: CopasRules.State, _: GameOutcome) -> GameResult {
        let score = "Você terminou com \(points(state.scores[0])). Os outros: "
            + state.scores.dropFirst().map(String.init).formatted(.list(type: .and).locale(.init(identifier: "pt_BR"))) + "."
        guard state.leaders.contains(0) else { return GameResult("Você perdeu", score, symbol: "flag.fill") }
        return GameResult(state.leaders.count == 1 ? "Você venceu" : "Você empatou em primeiro", score, symbol: "crown.fill")
    }
}
