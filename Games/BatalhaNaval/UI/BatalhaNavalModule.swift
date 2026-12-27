import BatalhaNavalRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum BatalhaNavalModule: GameModule {
    public static let info = GameInfo(
        id: "batalha-naval",
        title: "Batalha Naval",
        tagline: "Esconda a sua frota e afunde a do adversário, tiro a tiro.",
        family: .board,
        rules: [
            "Cada lado esconde uma frota em um mar de 10 por 10. Os navios ficam em linha reta, na horizontal ou na vertical.",
            "Na sua vez, atire em uma casa do mar adversário: **água** ou **acerto**. Um navio afunda quando todas as casas dele são atingidas.",
            "Vence quem afundar primeiro a frota inteira do outro.",
            "Na regra clássica os navios **não se encostam**, nem na diagonal, e quem perde um navio **avisa** qual foi.",
            "Em **Novo jogo** você muda a frota, os tiros por vez (um; atirar de novo ao acertar; três; um por navio que restar), o encosto e o aviso de afundamento.",
        ],
        controls: [
            "**Antes da batalha:** arraste um navio para mudá-lo de lugar e clique nele para girar.",
            "No teclado, use as **setas**, **Espaço** para pegar e soltar um navio, **R** para girar, **Esc** para desistir e **Return** para começar.",
            "**Na batalha:** clique em uma casa para atirar, ou use as **setas** e **Espaço**.",
            "**Botão direito** ou **Control-clique** põe e tira uma marca sua de \"água aqui\".",
        ])

    public static func makeScreen(store: SaveStore) -> some View { BatalhaNavalScreen(store: store) }
    public static func makeArtwork() -> some View { BatalhaNavalArtwork() }
}

private struct BatalhaNavalScreen: View {
    @State private var session: GameSession<BatalhaNavalRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.line)
    @AppStorage("batalha-naval.marcaAguaCerta") private var marksWake = true

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: BatalhaNavalModule.info.id, store: store,
            computer: .players(pause: .milliseconds(700)) { state, _ in
                state.isPlacing ? [:] : [BatalhaNavalRules.computer: BatalhaNavalComputer(level: state.options.level)]
            }))
    }

    var body: some View {
        GameScaffold(
            BatalhaNavalModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                Group {
                    if state.isPlacing {
                        BatalhaNavalPlacement(state: state, session: session)
                    } else {
                        BatalhaNavalBattle(state: state, session: session, marksWake: marksWake)
                    }
                }
                .id(session.match?.seed)
            },
            optionsForm: { BatalhaNavalOptionsForm(options: $0) })
            .toolbar {
                ToolbarItem {
                    Toggle("Marcar água em volta dos afundados", systemImage: "circle.dotted", isOn: $marksWake)
                        .help(marksWake ? "Não marcar a água em volta dos afundados" : "Marcar a água em volta dos afundados")
                        .disabled(session.state.map { $0.options.allowsTouching || !$0.options.announcesSunk } ?? false)
                }
            }
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: BatalhaNavalRules.State, _ new: BatalhaNavalRules.State) -> Cue? {
        if new.isPlacing {
            // Da frota do outro, nada se ouve.
            let moved = zip(old.seas[0].ships, new.seas[0].ships).count { $0 != $1 }
            return moved == 0 ? nil : moved == 1 ? .place : .shuffle
        }
        guard let side = new.seas.indices.first(where: { new.seas[$0].shots.count > old.seas[$0].shots.count }),
              let shot = new.seas[side].shots.last else { return .turn }
        return switch new.marks(on: side)[BatalhaNavalRules.size.index(shot)] {
        case .hit: .capture
        case .sunk: side == 1 ? .complete(step: 3) : .complete(step: 0)
        case .miss, .unknown: .lift
        }
    }

    private func caption(_ state: BatalhaNavalState) -> String {
        if state.winner != nil { return "Fim de jogo" }
        if state.isPlacing { return "Posicione a sua frota" }
        guard state.turn == BatalhaNavalRules.person else { return RoomNames.turn(of: 1, "Vez do computador") }
        return state.shotsLeft > 1 ? "Sua vez · \(state.shotsLeft) tiros" : "Sua vez"
    }

    private func result(_ state: BatalhaNavalState, _: GameOutcome) -> GameResult {
        // Os tiros de cada um caíram no mar do outro.
        let message = "Tiros: você \(state.seas[1].shots.count), \(RoomNames.opponent ?? "computador") \(state.seas[0].shots.count)."
        return state.winner == BatalhaNavalRules.person
            ? GameResult("Você venceu", message, symbol: "crown.fill")
            : GameResult("Você perdeu", message, symbol: "flag.fill")
    }
}
