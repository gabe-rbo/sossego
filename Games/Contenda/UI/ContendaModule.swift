import ChimeKit
import ContendaRules
import Foundation
import SuiteCore
import SuiteUI
import SwiftUI

public enum ContendaModule: GameModule {
    public static let info = GameInfo(
        id: "contenda",
        title: "Contenda",
        tagline: "Junte tropas, cruze as divisas e cumpra seu objetivo antes dos outros.",
        family: .board,
        rules: [
            "Cada um recebe um **objetivo secreto**: conquistar regiões, ter muitas terras ou eliminar alguém. Vence quem o cumprir primeiro, na própria vez.",
            "No começo da vez você recebe **uma tropa a cada duas terras**, no mínimo três. Quem tem uma **região inteira** ganha também o bônus dela, que só entra nela.",
            "Para **atacar** uma terra vizinha, por terra ou pelas rotas de barco, é preciso ter duas tropas ou mais na sua. Uma tropa sempre fica.",
            "Cada lado lança **até três dados**, um por tropa. Os maiores se enfrentam, depois os do meio e os menores: quem tira menos perde uma tropa, e **o empate é de quem defende**.",
            "Ao vencer a última tropa, a terra é sua: leve para lá de uma a três tropas, no máximo tantas quantos dados lançou.",
            "No fim da vez, **desloque** tropas entre terras suas vizinhas. Cada tropa anda uma vez só, e depois disso não se ataca mais.",
            "Quem conquistou alguma terra na vez ganha **uma carta**. Três figuras iguais ou três diferentes valem tropas: 4 na primeira troca da mesa, depois 6, 8, 10, 12, 15 e mais 5 a cada uma. A carta de uma terra sua ainda põe 2 tropas nela.",
            "Com **cinco cartas** é preciso trocar. Quem elimina alguém fica com as cartas dele.",
            "Se outro eliminar quem você devia eliminar, seu objetivo passa a ser ter muitas terras.",
            "Quem começa é sorteado. Na primeira vez, quem joga depois recebe tropas a mais, para compensar.",
            "Na primeira rodada ninguém ataca. Se você for eliminado, a partida acaba. Se ninguém vencer em **30 rodadas**, ganha quem tiver mais terras.",
        ],
        controls: [
            "Clique em uma terra sua para pôr tropas. **1**, **2** e **3** escolhem uma, cinco ou todas por clique.",
            "Para atacar, clique em uma terra sua e depois na vizinha. A placa mostra a chance de conquistar indo até o fim.",
            "**Atacar** lança uma vez, **Insistir** lança até conquistar ou restarem 3 tropas, **Deslocar** leva tropas. As teclas são **1**, **2** e **3**.",
            "Depois de conquistar, escolha quantas tropas levar: clique na terra nova para levar todas ou na antiga para não levar mais.",
            "Teclado: **setas** andam pelo mapa, **Return** é o clique, **Esc** volta, **T** troca cartas e **P** passa a vez.",
            "**F** acelera as jogadas dos outros e **L** mostra o que aconteceu.",
            "Desfazer volta tropas postas, trocas e deslocamentos, mas não os dados nem a vez passada.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { ContendaScreen(store: store) }
    public static func makeArtwork() -> some View { ContendaArtwork() }
}

/// O ritmo dos outros, escolhido na barra.
enum Pace {
    static let key = "contenda-ritmo-rapido"
    static var isFast: Bool { UserDefaults.standard.bool(forKey: key) }
}

/// O computador em um ritmo que dá para acompanhar, e que pode ser acelerado no meio da vez.
private struct PacedComputer: ComputerPlayer {
    typealias Rules = ContendaRules

    let player: ContendaComputer

    func chooseMove(from observation: ContendaRules.Observation, seat: Seat, random: inout SeededGenerator) throws -> ContendaMove {
        let move = try player.chooseMove(from: observation, seat: seat, random: &random)
        // A pausa vem antes da jogada, para a anterior ficar à vista. A batalha que acabou de sair pede mais tempo.
        var beats = observation.table.battle != nil && observation.table.phase != .place ? 9 : 5
        if case .began = observation.table.news.last { beats = 8 }
        if case .occupy = move { beats = 3 }
        for beat in 0..<beats where !(Pace.isFast && beat > 0) {
            try Task.checkCancellation()
            Thread.sleep(forTimeInterval: 0.05)
        }
        return move
    }
}

private struct ContendaScreen: View {
    @State private var session: GameSession<ContendaRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.line)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: ContendaModule.info.id, store: store,
            computer: .players(pause: .milliseconds(60)) { _, options in
                let player = PacedComputer(player: ContendaComputer(level: options.level))
                return Dictionary(uniqueKeysWithValues: (1..<options.players).map { (Seat($0), player as any ComputerPlayer<ContendaRules>) })
            }))
    }

    var body: some View {
        GameScaffold(
            ContendaModule.info, session: session, backdrop: ContendaStyle.backdrop,
            caption: caption, result: result,
            board: { state in
                ContendaTableView(
                    view: ContendaRules.observation(of: state, for: Seat(0)),
                    goals: state.table.isOver ? state.goals : nil,
                    canPlay: session.acceptsInput && state.table.turn == 0,
                    lost: lost(state),
                    play: { session.play($0) })
                    .id(session.match?.seed)
            },
            optionsForm: { ContendaOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O que os outros tomaram desde a última vez de quem olha.
    private func lost(_ state: ContendaState) -> [Int] {
        guard state.table.turn == 0, state.table.phase == .place, let match = session.match else { return [] }
        var index = match.cursor
        while index > 0, match.state(after: index).table.turn == 0 { index -= 1 }
        while index > 0, match.state(after: index).table.turn != 0 { index -= 1 }
        let before = match.state(after: index).table
        guard before.turn == 0 else { return [] }
        return before.owner.indices.filter { before.owner[$0] == 0 && state.table.owner[$0] != 0 }
    }

    /// O som de uma jogada. Tudo o que toca está à vista na mesa.
    private func cue(_ old: ContendaState, _ new: ContendaState) -> Cue? {
        let news = new.table.news.suffix(max(0, new.table.newsCount - old.table.newsCount))
        for event in news {
            switch event {
            case .fought(let battle): return battle.isConquest ? .capture : .dice
            case .placed: return .place
            case .exchanged: return .card
            case .moved: return .slide
            case .began(let seat, _): return seat == 0 ? .turn : nil
            case .drew, .eliminated, .won: continue
            }
        }
        return nil
    }

    private func caption(_ state: ContendaState) -> String {
        if state.table.isOver { return "Fim da partida" }
        let who = state.table.turn == 0 ? "Sua vez" : "Vez de \(ContendaText.name(state.table.turn))"
        let limit = state.table.options.rounds
        return "\(who) · rodada \(state.table.round)" + (limit > 0 ? " de \(limit)" : "")
    }

    private func result(_ state: ContendaState, _: GameOutcome) -> GameResult {
        guard case .over(let winner, let ending) = state.table.phase else { return GameResult("Fim da partida", "") }
        let who = ContendaText.name(winner), goal = ContendaText.goal(state.goals[winner], state.table)
        let why = switch ending {
        case .goal: "Objetivo cumprido: \(goal.prefix(1).lowercased() + goal.dropFirst())."
        case .last: "Não restou mais ninguém no mapa."
        case .rounds: "As rodadas acabaram, com \(ContendaText.lands(state.table.lands(winner)))."
        case .peopleOut: "\(who) estava na frente, com \(ContendaText.lands(state.table.lands(winner)))."
        }
        if winner == 0 { return GameResult("Você venceu", why, symbol: "flag.checkered") }
        return GameResult(ending == .peopleOut ? "Você foi eliminado" : "\(who) venceu", why, symbol: "flag.fill")
    }
}

private struct ContendaOptionsForm: View {
    @Binding var options: ContendaOptions

    var body: some View {
        Picker("Jogadores", selection: $options.players) { ForEach(Array(ContendaOptions.playerRange), id: \.self) { Text("\($0)").tag($0) } }
        LevelPicker($options.level)
        Picker("Mapa", selection: $options.map) {
            Text("Mar Interno, 40 terras").tag(ContendaOptions.Map.innerSea)
            Text("Duas Margens, 24 terras").tag(ContendaOptions.Map.twoShores)
        }
        PresetPicker(selection: $options, presets: [("Clássica", .classic), ("Aberta", .open), ("Rápida", .quick)], applying: { $0.with(rulesOf: $1) })
        Picker("Para vencer", selection: $options.aim) {
            Text("objetivo secreto").tag(ContendaOptions.Aim.secret)
            Text("ter três quintos do mapa").tag(ContendaOptions.Aim.share)
            Text("eliminar todos").tag(ContendaOptions.Aim.all)
        }
        Picker("Duração", selection: $options.rounds) {
            ForEach(ContendaOptions.roundLimits, id: \.self) { Text($0 == 0 ? "até alguém vencer" : "\($0) rodadas").tag($0) }
        }
        Picker("Dados da defesa", selection: $options.defenseDice) {
            Text("até 3").tag(3)
            Text("até 2").tag(2)
        }
        Picker("Uma tropa por vez a cada", selection: $options.landsPerTroop) {
            Text("2 terras").tag(2)
            Text("3 terras").tag(3)
        }
        Picker("Tropas por terra no começo", selection: $options.opening) { ForEach(ContendaOptions.openings, id: \.self) { Text("\($0)").tag($0) } }
        Picker("Troca de cartas", selection: $options.exchange) {
            Text("vale cada vez mais").tag(ContendaOptions.Exchange.growing)
            Text("vale pelas figuras").tag(ContendaOptions.Exchange.fixed)
            Text("sem cartas").tag(ContendaOptions.Exchange.none)
        }
        Picker("Deslocar no fim da vez", selection: $options.redeploy) {
            Text("entre vizinhas, à vontade").tag(ContendaOptions.Redeploy.neighbors)
            Text("uma vez, por qualquer caminho").tag(ContendaOptions.Redeploy.path)
        }
        Toggle("Levar no máximo 3 tropas ao conquistar", isOn: $options.limitsAdvance)
        Toggle("Bônus da região só entra nela", isOn: $options.keepsBonusHome)
        Toggle("Primeira rodada sem ataques", isOn: $options.opensInPeace)
    }
}

/// Um pedaço do mapa para o cartão da biblioteca.
struct ContendaArtwork: View {
    var body: some View {
        Canvas { context, size in
            let world = ContendaOptions.Map.innerSea.world, owners = [1, 1, 0, 1, 1, 0, 1, 2, 2, 2, 2, 0, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 0, 0, 0, 0, 1, 1, 0, 1, 1, 0, 1, 1, 0, 0, 0, 3, 3]
            // Aproxima do mar interno.
            let unit = max(size.width / 58, size.height / 34)
            func at(_ point: MapPoint) -> CGPoint { CGPoint(x: size.width / 2 + (point.x - 44) * unit, y: size.height / 2 + (point.y - 32) * unit) }
            func path(_ loops: [[MapPoint]]) -> Path {
                var path = Path()
                for loop in loops {
                    path.addLines(loop.map(at))
                    path.closeSubpath()
                }
                return path
            }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ContendaStyle.sea))
            context.stroke(path(world.shape.regionOutlines.flatMap { $0 }), with: .color(ContendaStyle.shore), style: StrokeStyle(lineWidth: unit * 1.7, lineJoin: .round))
            for place in owners.indices {
                let land = path(world.shape.outlines[place])
                context.fill(land, with: .color(ContendaStyle.land(Int8(owners[place]))))
                context.stroke(land, with: .color(ContendaStyle.border.opacity(0.45)), lineWidth: unit * 0.15)
            }
            for region in world.shape.regionOutlines { context.stroke(path(region), with: .color(ContendaStyle.border.opacity(0.85)), lineWidth: unit * 0.32) }
            for place in owners.indices {
                ContendaStyle.drawToken(context, owner: owners[place], troops: [3, 1, 8, 2, 5, 1, 4][place % 7], center: at(world.shape.centers[place]), radius: unit * 2.3)
            }
        }
    }
}
