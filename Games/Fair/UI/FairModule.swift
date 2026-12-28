import ArcadeKit
import ChimeKit
import FairRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum FairModule: GameModule {
    public static let info = GameInfo(
        id: "fair",
        title: "Quermesse",
        tagline: "Mãos de pôquer em fila: a ordem das cartas faz a conta.",
        family: .cards,
        rules: [
            "Vença **7 noites** de três rodadas. Em cada rodada, junte a meta de pontos antes de acabarem as mãos.",
            "Jogue de uma a cinco cartas **em fila**: a ordem em que você escolhe é a ordem em que elas contam.",
            "O tipo de mão dá **pontos** e **multiplicador**; cada carta que pontua soma o seu valor (o número; "
                + "valete 11, dama 12, rei 13, ás 15). No fim, pontos × multiplicador.",
            "**Cor** é um tipo novo: cinco cartas da mesma cor, vermelhas ou pretas.",
            "Entre as rodadas, a **barraca** vende prendas (até seis), receitas que sobem um tipo de mão e "
                + "serviços para o baralho. Efeito de carta só vale para carta que pontua.",
            "As prendas contam da esquerda para a direita, então um **×** rende mais depois dos **+**.",
            "Todo fim de noite é um **leilão**, com uma regra que atrapalha.",
            "O prêmio cresce com as mãos que sobram e com os pontos acima da meta.",
        ],
        controls: [
            "**Clique** nas cartas para montar a fila e use **Jogar mão** ou **Descartar**.",
            "No teclado, **1** a **9**, **0**, **-** e **=** escolhem as cartas, da primeira à décima segunda.",
            "**Return** joga, **D** descarta e **S** muda a ordem da mão.",
            "Na barraca, **R** renova e **Return** segue. Clique numa prenda sua para mover ou vender.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { FairScreen(store: store) }

    public static func makeArtwork() -> some View { FairArtwork() }
}

private struct FairScreen: View {
    @State private var session: GameSession<FairRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    private let records: ScoreRecords

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(game: FairModule.info.id, store: store))
        records = ScoreRecords(game: FairModule.info.id, store: store)
    }

    var body: some View {
        GameScaffold(
            FairModule.info, session: session, backdrop: Theme.felt,
            caption: { state in "\(state.difficulty.name) · baralho \(state.deckStyle.name.lowercased())" },
            result: { state, outcome in
                let hand = "Maior mão: \(state.bestHand.formatted(.number.locale(.init(identifier: "pt_BR")))) pontos"
                    + (state.bestHand > best ? ", um recorde." : ". O recorde é \(best.formatted(.number.locale(.init(identifier: "pt_BR")))).")
                return outcome == .solved
                    ? GameResult("A quermesse é sua!", "Sete noites vencidas. \(hand)", symbol: "trophy.fill")
                    : GameResult("A festa acabou", "Você chegou à noite \(state.night). \(hand)",
                                 symbol: "moon.zzz.fill")
            },
            board: { state in FairBoard(state: state, session: session) },
            optionsForm: { options in
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(FairOptions.Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Baralho", selection: options.deck) {
                    ForEach(FairOptions.Deck.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Text(options.wrappedValue.deck.text).font(.subheadline).foregroundStyle(Theme.quietInk)
            })
        .onChange(of: session.isPreparing, initial: true) {
            if !session.isPreparing { best = records.best(session.options.recordMode) }
        }
        .onChange(of: session.status) {
            if !session.status.isFinished {
                best = records.best(session.options.recordMode)
            } else if let hand = session.state?.bestHand {
                records.submit(hand, mode: session.options.recordMode)
            }
        }
        .onChange(of: session.options) { best = records.best(session.options.recordMode) }
        .sounds(chimes, music: music, in: session) { old, new in
            // A meta da rodada foi batida.
            if new.isShopping, !old.isShopping { return .complete(step: 4) }
            if new.isShopping || old.isShopping {
                if !new.isShopping { return .shuffle }
                return new.trinkets.count < old.trinkets.count ? .lift : new.money < old.money ? .place : .select
            }
            // A mão que marcou sobe a nota com o quanto valeu perto da meta.
            if new.handsPlayed > old.handsPlayed { return .complete(step: min(3, 4 * (new.score - old.score) / max(1, new.target))) }
            return .card
        }
    }
}
