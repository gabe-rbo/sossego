import ChimeKit
import DominoRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum DominoModule: GameModule {
    public static let info = GameInfo(
        id: "domino",
        title: "Dominó",
        tagline: "Em duplas ou um contra um: encaixe, tranque e bata.",
        family: .board,
        rules: [
            "São 28 peças, da **branca** à carroça de sena, e cada um recebe **sete**. Na sua vez, encoste em uma das duas pontas da fila uma peça com o mesmo número.",
            "Na primeira rodada sai quem tem a **maior carroça** (a peça com o mesmo número dos dois lados), e é ela que abre.",
            "Vence a rodada quem **bate**: põe a última peça. A batida simples vale **1**, a de carroça **2**, o **lá e lô** (a peça servia nas duas pontas) **3** e a **cruzada** (carroça que servia nas duas) **4**.",
            "**Jogo trancado:** se ninguém pode jogar nem comprar, marca **1** quem ficou com menos pontos nas peças.",
            "**Em duplas**, o parceiro senta à sua frente e os pontos são dos dois. Sem peça que sirva, passa a vez.",
            "**Cada um por si**, a mesa também tem quatro, e quem vence a rodada marca sozinho.",
            "**Um contra um** tem monte: sem peça que sirva, compra até aparecer uma.",
            "A partida vai a **6 pontos**. Contando pela soma, quem vence a rodada marca as peças que sobraram com o outro lado, até 100. Duração, compra e desempates mudam em Novo jogo.",
            "Nas **pontas de cinco em cinco**, marca na hora quem deixa as pontas somando 5, 10, 15 ou mais, sempre múltiplo de 5. A carroça na ponta conta os dois lados. Quem bate ainda marca as peças que sobraram com os outros, sem os pontos quebrados.",
        ],
        controls: [
            "Clique em uma peça para jogá-la, ou arraste até a ponta da fila. Se ela serve nas duas, clique na ponta.",
            "**Comprar**, **Passar** e **Próxima rodada** são botões.",
            "Teclado: **← →** escolhem a peça e, depois, a ponta; **Espaço** ou **Return** joga; **C** compra, **P** passa, **Esc** desmarca. Espaço também compra, passa ou segue quando é o que resta.",
            "**Comprar e passar sozinho**, na barra de ferramentas, faz isso por você.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { DominoScreen(store: store) }
    public static func makeArtwork() -> some View { DominoArtwork() }
}

private struct DominoScreen: View {
    @State private var session: GameSession<DominoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)
    @AppStorage("domino.compraSozinho") private var isAutomatic = false

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: DominoModule.info.id, store: store,
            computer: .players(pause: .milliseconds(800)) { state, _ in
                let level = state.options.level
                return Dictionary(uniqueKeysWithValues: (1..<state.options.seatCount).map {
                    (Seat($0), DominoComputer(level: level) as any ComputerPlayer<DominoRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            DominoModule.info, session: session, backdrop: Theme.felt,
            caption: caption,
            result: result,
            board: { state in
                DominoTableView(
                    state: state, canAct: session.acceptsInput,
                    // Depois de um Desfazer, não refaz a jogada por conta própria.
                    isAutomatic: isAutomatic && !session.canRedo,
                    position: session.match?.cursor ?? 0
                ) { session.play($0) }
                    .id(session.match?.seed)
            },
            optionsForm: { DominoOptionsForm(options: $0) })
            .toolbar {
                ToolbarItem {
                    Toggle(isOn: $isAutomatic) {
                        Label("Comprar e passar sozinho", systemImage: "forward.circle")
                    }
                    .help("Comprar e passar sozinho")
                }
            }
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: DominoRules.State, _ new: DominoRules.State) -> Cue? {
        if new.roundNumber != old.roundNumber { return .shuffle }
        if let result = new.result, old.result == nil { return .complete(step: result.team == 0 ? 4 : 0) }
        guard new.events.count > old.events.count else { return nil }
        return switch new.events.last?.action {
        case .played: .stone
        case .drew: .slide
        case .passed: .refuse
        case nil: nil
        }
    }

    private func caption(_ state: DominoState) -> String {
        let names = DominoNames(state.options)
        var parts = [names.scores(state.scores), "até \(state.options.target)"]
        if state.winner != nil {
            parts.append("Fim da partida")
        } else if state.phase == .over {
            parts.append("Fim da rodada")
        } else {
            parts.append(names.turn(of: state.turn))
        }
        return parts.joined(separator: " · ")
    }

    private func result(_ state: DominoState, _: GameOutcome) -> GameResult {
        if state.options.table == .solo {
            let names = DominoNames(state.options), winner = state.winner ?? 0
            let score = "Placar final: " + state.scores.indices.map { "\(names.seat($0)) \(state.scores[$0])" }.joined(separator: ", ") + "."
            return GameResult(winner == 0 ? "Você venceu" : "\(names.subject(winner)) venceu", score,
                              symbol: winner == 0 ? "crown.fill" : "flag.fill")
        }
        let score = "Placar final: \(state.scores[0]) a \(state.scores[1])."
        let isPairs = state.options.table == .pairs
        return state.winner == 0
            ? GameResult(isPairs ? "Vocês venceram" : "Você venceu", score, symbol: "crown.fill")
            : GameResult(isPairs ? "Vocês perderam" : "Você perdeu", score, symbol: "flag.fill")
    }
}
