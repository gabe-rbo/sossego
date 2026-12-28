import ChimeKit
import Foundation
import NascenteRules
import SuiteCore
import SuiteUI
import SwiftUI
import Synchronization

public enum NascenteModule: GameModule {
    public static let info = GameInfo(
        id: "nascente",
        title: "Nascente",
        tagline: "Explore, funde vilas e faça seu povo crescer.",
        family: .board,
        rules: [
            "Você começa com uma capital, duas tropas e pouco à vista. Cada casa por onde passar **descobre o mapa** em volta.",
            "Pare uma tropa em uma **nascente** e funde uma vila por \(NascenteRules.foundingCost) víveres. Uma vila sem povo é de quem chegar.",
            "Colher, caçar, plantar e minerar no seu território trazem **moradores**. Com moradores bastantes a vila sobe de nível, rende mais **víveres**, sustenta mais uma tropa e ganha uma melhoria à sua escolha.",
            "Os **saberes** abrem trabalhos e tropas novas. Cada povo já começa com um. Quanto mais vilas você tem, mais eles custam.",
            "Uma tropa anda e depois ataca, uma vez cada, e **para ao passar ao lado de um inimigo**. O dano depende da vida dela, e quem defende **em mata, serra ou vila** resiste mais. De perto, quem sobrevive revida.",
            "Para tomar uma vila de outro povo, **entre nela e aguente até a sua próxima vez**. Cercada, ela não rende, e os moradores ferem quem está dentro.",
            "Quem perde a **capital** sai da partida: as tropas somem e as vilas que restam ficam sem povo.",
            "Tropas que não andam nem atacam se recuperam, mais depressa em casa.",
            "Em **Prestígio**, vence quem tiver mais ao fim das rodadas. Vilas, níveis, território, saberes, tropas e casas descobertas contam.",
            "Em **Domínio**, vence quem derrubar todos. Se as rodadas acabarem antes, ganha quem tiver mais vilas, e o prestígio desempata.",
            "Não há barcos: a água só serve para pescar e para proteger.",
        ],
        controls: [
            "Clique em uma tropa e depois em uma casa marcada para andar, ou em um inimigo contornado para atacar. Pare o ponteiro sobre ele para ver o dano antes.",
            "Clique de novo na mesma casa para passar da **tropa** para a **vila** embaixo dela.",
            "Clique em uma vila para recrutar, ou em uma casa do seu território para trabalhar nela. O **sinal de mais** marca onde já dá.",
            "Tropas com um **anel** ainda podem agir.",
            "Teclado: **Tab** vai à próxima tropa, **setas** andam pelo mapa, **Return** é o clique, **1** a **9** escolhem o botão da barra e **Esc** solta.",
            "**S** abre os saberes, **P** passa a vez, **L** mostra o que aconteceu e **F** acelera os outros.",
            "Desfazer volta até a última jogada que descobriu alguma casa.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { NascenteScreen(store: store) }
    public static func makeArtwork() -> some View { NascenteArtwork() }
}

/// O ritmo dos outros, escolhido na barra.
enum Pace {
    static let key = "nascente-ritmo-rapido"
    static var isFast: Bool { UserDefaults.standard.bool(forKey: key) }
}

/// O que a pessoa já descobriu, para o computador saber quais jogadas ela verá. Só muda o ritmo, nunca a jogada.
private final class Sight: Sendable {
    private struct Memory { var seen = TileSet(), wasVisible = false, pauses = 0 }
    private let memory = Mutex(Memory())

    func look(_ seen: TileSet) { memory.withLock { $0.seen = seen } }

    /// A pessoa voltou a jogar: a próxima espera começa do ritmo normal.
    func rest() { memory.withLock { $0.pauses = 0 } }

    /// Quanto esperar antes desta jogada, em vigésimos de segundo: porque ela será vista, ou para a anterior ficar à vista.
    /// Quando há muito a mostrar, o ritmo aperta aos poucos.
    func beats(before move: NascenteMove, afterStrike: Bool) -> Int {
        memory.withLock { memory in
            let isVisible = switch move {
            case .step(let from, let to), .strike(let from, let to): memory.seen.contains(from) && memory.seen.contains(to)
            case .found(let tile), .take(let tile), .recruit(_, let tile), .work(_, let tile): memory.seen.contains(tile)
            case .study, .choose, .endTurn, .unseen: false
            }
            defer { memory.wasVisible = isVisible }
            guard isVisible || memory.wasVisible else { return 0 }
            memory.pauses += 1
            let hurry = max(0, memory.pauses - 5)
            return afterStrike ? max(5, 10 - hurry) : max(2, 7 - hurry)
        }
    }
}

/// O computador em um ritmo que dá para acompanhar. O que acontece onde a pessoa não vê passa depressa.
private struct PacedComputer: ComputerPlayer {
    typealias Rules = NascenteRules

    let player: NascenteComputer
    let sight: Sight

    func chooseMove(from observation: NascenteState, seat: Seat, random: inout SeededGenerator) throws -> NascenteMove {
        let move = try player.chooseMove(from: observation, seat: seat, random: &random)
        let afterStrike = if case .struck = observation.news.last?.event { true } else { false }
        let beats = sight.beats(before: move, afterStrike: afterStrike)
        for beat in 0..<beats where !(Pace.isFast && beat > 0) {
            try Task.checkCancellation()
            Thread.sleep(forTimeInterval: 0.05)
        }
        return move
    }
}

private struct NascenteScreen: View {
    @State private var session: GameSession<NascenteRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)
    private let sight: Sight

    init(store: SaveStore) {
        let sight = Sight()
        self.sight = sight
        _session = State(initialValue: GameSession(
            game: NascenteModule.info.id, store: store,
            computer: .players(pause: .milliseconds(12)) { _, options in
                let player = PacedComputer(player: NascenteComputer(level: options.level), sight: sight)
                return Dictionary(uniqueKeysWithValues: (1..<options.players).map { (Seat($0), player as any ComputerPlayer<NascenteRules>) })
            }))
    }

    var body: some View {
        GameScaffold(
            NascenteModule.info, session: session, backdrop: NascenteStyle.backdrop,
            caption: caption, result: result,
            board: { state in
                let view = NascenteRules.view(of: state, for: Seat(0))
                NascenteTableView(state: view, canPlay: session.acceptsInput && state.turn == 0, play: { session.play($0) })
                    .id(session.match?.seed)
                    .onChange(of: view.seen[0], initial: true) { sight.look(view.seen[0]) }
                    .onChange(of: view.turn) { if view.turn == 0 { sight.rest() } }
            },
            optionsForm: { NascenteOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só do que quem olha pode ver.
    private func cue(_ old: NascenteState, _ new: NascenteState) -> Cue? {
        let old = NascenteRules.view(of: old, for: Seat(0)), new = NascenteRules.view(of: new, for: Seat(0))
        for news in News.fresh(from: old.news, to: new.news).reversed() {
            switch news.event {
            case .fell, .took: return .capture
            case .struck(let strike): return strike.killsDefender || strike.killsAttacker ? .capture : .stone
            case .resisted: return .stone
            case .grew(let seat, _, let level): return seat == 0 ? .complete(step: level - 2) : .select
            case .founded: return .place
            case .learned: return .card
            }
        }
        if new.turn == 0, old.turn != 0 { return .turn }
        guard old.turn == 0 else { return nil }
        if old.troops.count < new.troops.count || old.works != new.works || old.goods != new.goods || old.roads != new.roads { return .place }
        return old.troops.map(\.tile) != new.troops.map(\.tile) ? .slide : nil
    }

    private func caption(_ state: NascenteState) -> String {
        if state.isOver { return "Fim da partida" }
        return "\(state.turn == 0 ? "Sua vez" : "Vez dos \(NascenteText.name(state.turn, state))") · rodada \(state.round) de \(state.options.rounds)"
    }

    private func result(_ state: NascenteState, _: GameOutcome) -> GameResult {
        guard case .over(let winners) = state.phase, let winner = winners.first else { return GameResult("Fim da partida", "") }
        let mine = state.prestige[0], best = state.seats.dropFirst().filter { state.isAlive[$0] }.map { state.prestige[$0] }.max() ?? 0
        let why = if state.seats.count(where: { state.isAlive[$0] }) == 1 { "Todos os outros povos caíram." }
            else if !state.isAlive[0] { "Sua capital foi tomada." }
            else if state.options.aim == .conquest { "Você terminou com \(quantity(state.villageCount(0), "vila", "vilas")) e \(tally(mine)) de prestígio." }
            else { "Você fez \(tally(mine)) de prestígio, e o melhor dos outros, \(tally(best))." }
        if winners.contains(0) { return GameResult(winners.count > 1 ? "Empate" : "Você venceu", why, symbol: "flag.checkered") }
        return GameResult(state.isAlive[0] ? "Os \(NascenteText.name(winner, state)) venceram" : "Seu povo caiu", why, symbol: "flag.fill")
    }
}

private struct NascenteOptionsForm: View {
    @Binding var options: NascenteOptions

    var body: some View {
        Picker("Povos", selection: $options.players) { ForEach(Array(NascenteOptions.playerRange), id: \.self) { Text("\($0)").tag($0) } }
        LevelPicker($options.level)
        // Cada modo tem a sua duração de costume.
        Picker("Para vencer", selection: Binding { options.aim } set: { (options.aim, options.rounds) = ($0, $0.usualRounds) }) {
            Text("Mais prestígio").tag(NascenteOptions.Aim.prestige)
            Text("Derrubar todos").tag(NascenteOptions.Aim.conquest)
        }
        Picker("Duração", selection: $options.rounds) { ForEach(NascenteOptions.roundChoices, id: \.self) { Text("\($0) rodadas").tag($0) } }
        Picker("Mapa", selection: $options.size) {
            Text("Pequeno").tag(NascenteOptions.Size.small)
            Text("Médio").tag(NascenteOptions.Size.medium)
            Text("Grande").tag(NascenteOptions.Size.large)
        }
    }
}

/// Um pedaço de mapa para o cartão da biblioteca.
struct NascenteArtwork: View {
    var body: some View {
        Canvas { context, size in
            let unit = max(size.width / 9.2, size.height / 6.2), columns = 7, rows = 6
            let land = Array("wfhhwff" + "ffwfffa" + "hffffaa" + "wfffwfa" + "ffhfffw" + "wwfffhh"), goods: [Int: Goods] = [8: .fruit, 12: .spring, 16: .fruit, 22: .soil, 19: .fish, 32: .spring, 25: .game, 3: .ore]
            func center(_ tile: Int) -> CGPoint {
                let row = tile / columns, column = tile % columns
                return CGPoint(x: size.width / 2 + unit * sqrt(3) * (CGFloat(column) - 3 + (row % 2 == 1 ? 0.5 : 0) - 0.25), y: size.height / 2 + unit * 1.5 * (CGFloat(row) - 2.4))
            }
            func hex(_ center: CGPoint) -> Path {
                var path = Path()
                path.addLines((0..<6).map { CGPoint(x: center.x + unit * 0.985 * cos(.pi / 3 * CGFloat($0) - .pi / 2), y: center.y + unit * 0.985 * sin(.pi / 3 * CGFloat($0) - .pi / 2)) })
                path.closeSubpath()
                return path
            }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(NascenteStyle.fog))
            for tile in 0..<columns * rows {
                let terrain: Terrain = switch land[tile] {
                case "w": .wood
                case "h": .hill
                case "a": .water
                default: .field
                }
                context.fill(hex(center(tile)), with: .color(NascenteStyle.ground(terrain)))
                NascenteStyle.drawLand(context, terrain, goods[tile] ?? .none, tile == 23 ? .farm : nil, at: center(tile), unit: unit)
            }
            for (tile, seat) in [(17, 0), (29, 1)] {
                let p = center(tile)
                NascenteStyle.drawSymbol(context, "house.fill", at: p, size: unit * 1.35, color: NascenteStyle.people(seat))
            }
            for (tile, kind, seat) in [(10, UnitKind.rider, 0), (24, .spear, 0), (31, .archer, 1)] {
                NascenteStyle.drawPiece(context, kind, seat, at: center(tile), radius: unit * 0.62)
            }
        }
    }
}
