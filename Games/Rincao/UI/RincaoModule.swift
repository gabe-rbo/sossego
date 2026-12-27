import ChimeKit
import Foundation
import RincaoRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum RincaoModule: GameModule {
    public static let info = GameInfo(
        id: "rincao",
        title: "Rincão",
        tagline: "Abra estradas, erga ranchos e vilas, e negocie com os vizinhos do vale.",
        family: .board,
        rules: [
            "Vence quem chegar primeiro a **10 pontos**, na própria vez. **Rancho** vale 1, **vila** vale 2.",
            "No começo, cada um funda dois ranchos, cada um com uma estrada. A segunda rodada volta na ordem contrária, e o segundo rancho já rende um bem de cada terreno em volta.",
            "Na sua vez, lance os dados. Todo terreno com o número que saiu dá um bem a cada rancho em volta dele e dois a cada vila, de quem for. Os pontinhos embaixo do número mostram a chance: **6** e **8** saem mais.",
            "Depois, construa e troque quanto quiser. **Estrada**: madeira e barro. **Rancho**: madeira, barro, milho e leite. **Vila**, no lugar de um rancho seu: 2 milhos e 3 pedras. **Carta**: milho, leite e pedra.",
            "Um rancho precisa encostar em uma estrada sua e ficar a **pelo menos duas beiras** de qualquer outro.",
            "**Trocas**: o armazém dá 1 bem por 4 iguais. Um rancho em um porto melhora a troca para 3 ou 2 por 1. Você também pode propor trocas aos vizinhos: eles topam, recusam ou fazem outra proposta.",
            "Quando sai **7**, ninguém recebe. Quem tem mais de 7 bens perde metade, e quem lançou leva o **Saci** para outro terreno e pega um bem ao acaso de um vizinho dali. Com o Saci em cima, o terreno não rende.",
            "**Cartas**, uma por vez e nunca na vez em que foi comprada. **Peneira**: leva o Saci como em um 7. **Mutirão**: duas estradas de graça. **Fartura**: dois bens do armazém. **Atravessador**: todos entregam a você o que tiverem de um bem. **Festa**: 1 ponto escondido.",
            "Valem **2 pontos** cada: a **maior estrada** seguida, com 5 ou mais, e **mais peneiras** jogadas, com 3 ou mais. Quem passar à frente toma o título.",
            "Em Novo jogo há três mapas, de 2 a 4 lugares, outros totais de pontos, dados equilibrados e um começo mais calmo.",
        ],
        controls: [
            "Clique nos lugares marcados no mapa para construir. Os botões **Estrada**, **Rancho** e **Vila** mostram só aqueles lugares.",
            "Em **Trocar**, use **−** no que você dá e **+** no que você quer. Depois, proponha aos vizinhos ou troque no armazém.",
            "Teclado: **Espaço** lança os dados, **setas** e **Return** escolhem no mapa, **1 a 5** são os botões, **6 a 9** jogam as cartas e **P** passa a vez.",
            "Ao escolher bens, **←** e **→** mudam o bem, **↑** e **↓** a quantidade, **Return** confirma e **Esc** volta.",
            "Em uma proposta: **S** topa, **N** recusa e **C** faz outra proposta.",
            "Os bens apagados ao lado de cada vizinho são o que ele **deve ter**, pelo que todos viram. O computador faz a mesma conta e nada mais. Clique no olho para esconder.",
            "Desfazer volta uma construção ou troca no armazém, mas não dados, cartas compradas nem respostas.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { RincaoScreen(store: store) }
    public static func makeArtwork() -> some View { RincaoArtwork() }
}

/// O computador em um ritmo que dá para acompanhar. Respostas são rápidas; dados e construções, mais lentos.
private struct PacedComputer: ComputerPlayer {
    typealias Rules = RincaoRules

    let player: RincaoComputer

    func chooseMove(
        from observation: RincaoRules.Observation, seat: Seat, random: inout SeededGenerator
    ) throws -> RincaoMove {
        let move = try player.chooseMove(from: observation, seat: seat, random: &random)
        let beats = switch move {
        case .reply, .withdraw, .discard: 0
        case .endTurn, .exchange: 4
        case .roll, .pave: 7
        case .found, .upgrade, .buyCard, .offer: 10
        default: 14
        }
        for _ in 0..<beats {
            try Task.checkCancellation()
            Thread.sleep(forTimeInterval: 0.05)
        }
        return move
    }
}

private struct RincaoScreen: View {
    @State private var session: GameSession<RincaoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: RincaoModule.info.id, store: store,
            computer: .players(pause: .milliseconds(260)) { _, options in
                let player = PacedComputer(player: RincaoComputer(level: options.level))
                return Dictionary(uniqueKeysWithValues: (1..<options.players).map {
                    (Seat($0), player as any ComputerPlayer<RincaoRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            RincaoModule.info, session: session, backdrop: RincaoStyle.backdrop,
            caption: caption, result: result,
            board: { state in
                RincaoTableView(
                    view: RincaoRules.observation(of: state, for: Seat(0)),
                    finalPoints: RincaoRules.status(of: state).isFinished ? state.table.seats.map(state.fullPoints) : nil,
                    canPlay: session.acceptsInput && state.table.decider == 0,
                    play: { session.play($0) },
                    answer: { session.playAutomatically([$0], every: .milliseconds(900)) })
                    .id(session.match?.seed)
            },
            optionsForm: { RincaoOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: RincaoRules.State, _ new: RincaoRules.State) -> Cue? {
        let news = new.table.news.suffix(min(new.table.newsCount - old.table.newsCount, new.table.news.count))
        // Uma jogada dá várias notícias. Vale a que se vê primeiro na mesa.
        for event in news {
            switch event {
            case .rolled: return .dice
            case .built(_, let building): return building == .town ? .complete(step: 3) : .place
            case .boughtCard, .played, .exchanged, .traded: return .card
            case .moved: return .capture
            case .offered: return .turn
            case .lost: return .slide
            case .replied, .gained, .shortage, .tookAll, .tookFromStore, .stole, .longRoad, .manySieves, .won: continue
            }
        }
        return nil
    }

    private func caption(_ state: RincaoState) -> String {
        if case .over = state.table.phase { return "Fim da partida" }
        let who = state.table.turn == 0 ? "Sua vez" : "Vez de \(RincaoText.name(state.table.turn))"
        return state.table.isFounding ? "\(who) · fundação" : "\(who) · até \(state.table.options.target) pontos"
    }

    private func result(_ state: RincaoState, _: GameOutcome) -> GameResult {
        let ranking = state.table.seats.sorted { state.fullPoints($0) > state.fullPoints($1) }
            .map { "\(RincaoText.name($0)) \(state.fullPoints($0))" }.joined(separator: ", ")
        guard case .over(let winner) = state.table.phase else { return GameResult("Fim da partida", ranking) }
        return winner == 0
            ? GameResult("Você venceu", "\(ranking).", symbol: "crown.fill")
            : GameResult("\(RincaoText.name(winner)) venceu", "\(ranking).", symbol: "flag.fill")
    }
}

private struct RincaoOptionsForm: View {
    @Binding var options: RincaoOptions

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(Array(RincaoOptions.playerRange), id: \.self) { Text("\($0)").tag($0) }
        }
        LevelPicker($options.level)
        Picker("Mapa", selection: $options.map) {
            ForEach(RincaoMap.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Text(options.map.note).font(.callout).foregroundStyle(.secondary)
        PresetPicker(selection: $options, presets: [("Clássica", .classic), ("Mansa", .gentle), ("Rápida", .quick)],
                     applying: { $0.with(rulesOf: $1) })
        Picker("Pontos para vencer", selection: $options.target) {
            ForEach(Array(RincaoOptions.targetRange), id: \.self) { Text("\($0)").tag($0) }
        }
        Picker("Com um 7, perde metade", selection: $options.handLimit) {
            ForEach(RincaoOptions.handLimits, id: \.self) { Text($0 == 0 ? "ninguém" : "quem tem mais de \($0) bens").tag($0) }
        }
        Toggle("Trocas entre vizinhos", isOn: $options.tradesWithPeople)
        if options.players == 2, options.tradesWithPeople {
            Text("A dois, o computador quase sempre recusa: o que ajuda você atrapalha a ele.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        Toggle("Espalhar os números bons", isOn: $options.spreadsNumbers)
        Toggle("Dados equilibrados", isOn: $options.evenDice)
        Toggle("Saci não incomoda quem tem 2 pontos", isOn: $options.sparesBeginners)
    }
}

/// Um pedaço do vale para o cartão da biblioteca.
struct RincaoArtwork: View {
    private static let tiles: [(Int, Int, Good?, Int)] = [
        (-4, -3, .milk, 0), (-2, -3, .wood, 9), (0, -3, .stone, 5), (2, -3, .corn, 0), (4, -3, .clay, 0), (-5, 0, .clay, 0), (-3, 0, .corn, 8),
        (-1, 0, .clay, 4), (1, 0, .milk, 6), (3, 0, .wood, 10), (5, 0, .stone, 0), (-4, 3, .wood, 0), (-2, 3, .stone, 0), (0, 3, nil, 0), (2, 3, .corn, 0), (4, 3, .milk, 0),
    ]

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(RincaoStyle.bank))
            let side = max(size.height / 3.2, size.width / 7.2)
            func at(_ x: Int, _ y: Int) -> CGPoint {
                CGPoint(x: size.width / 2 + CGFloat(x) * 0.866 * side, y: size.height / 2 + CGFloat(y) * 0.5 * side)
            }
            for (index, tile) in Self.tiles.enumerated() {
                RincaoStyle.drawLand(context, tile.2, center: at(tile.0, tile.1), side: side, seed: index)
                if tile.3 > 0 { RincaoStyle.drawNumber(context, tile.3, center: at(tile.0, tile.1), side: side, isLit: tile.3 == 6) }
            }
            for (a, b, player) in [((0, -1), (0, 1), 0), ((0, -1), (1, -2), 0), ((-2, 1), (-2, -1), 1), ((-2, -1), (-3, -2), 1), ((2, 1), (3, 2), 0), ((1, 2), (2, 1), 0), ((0, 1), (1, 2), 0)] {
                RincaoStyle.drawRoad(context, at(a.0, a.1), at(b.0, b.1), player: player, side: side)
            }
            RincaoStyle.drawBuilding(context, isTown: true, center: at(0, 1), player: 0, side: side)
            RincaoStyle.drawBuilding(context, isTown: false, center: at(1, -2), player: 0, side: side)
            RincaoStyle.drawBuilding(context, isTown: false, center: at(-2, 1), player: 1, side: side)
            RincaoStyle.drawSaci(context, center: at(3, 0), side: side)
        }
    }
}
