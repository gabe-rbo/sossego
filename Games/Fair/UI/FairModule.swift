import ArcadeKit
import FairRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum FairModule: GameModule {
    public static let info = GameInfo(
        id: "fair",
        title: "Quermesse",
        tagline: "Mãos de pôquer, prendas que se combinam e metas que sobem a cada noite.",
        family: .cards,
        rules: [
            "Vença **8 noites** de três rodadas. Em cada rodada, junte a meta de pontos antes de acabarem as mãos.",
            "Jogue de uma a cinco cartas. O tipo de mão dá **pontos** e **multiplicador**; cada carta que pontua soma "
                + "o seu valor (figuras valem 10, ás vale 11). No fim, pontos × multiplicador.",
            "Descartar troca cartas sem gastar mão.",
            "Entre as rodadas, a **barraca** vende prendas (até cinco), receitas que sobem um tipo de mão e "
                + "serviços para o baralho.",
            "**A ordem das prendas importa:** elas contam da esquerda para a direita, então um **×** rende mais "
                + "depois dos **+**.",
            "Todo fim de noite é um **leilão**, com uma regra que atrapalha.",
            "Dinheiro guardado rende juros: R$ 1 a cada R$ 5, até R$ 5 por rodada.",
        ],
        controls: [
            "**Clique** nas cartas para escolher e use **Jogar mão** ou **Descartar**.",
            "No teclado, **1** a **9** e **0** escolhem, **Return** joga, **D** descarta e **S** muda a ordem.",
            "Na barraca, **R** renova e **Return** segue. Clique numa prenda sua para mover ou vender.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { FairScreen(store: store) }

    public static func makeArtwork() -> some View { FairArtwork() }
}

private struct FairScreen: View {
    @State private var session: GameSession<FairRules>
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
                let hand = "Maior mão: \(state.bestHand.formatted()) pontos"
                    + (state.bestHand > best ? ", um recorde." : ". O recorde é \(best.formatted()).")
                return outcome == .solved
                    ? GameResult("A quermesse é sua!", "Oito noites vencidas. \(hand)", symbol: "trophy.fill")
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
                Text(options.wrappedValue.deck.text).font(.caption).foregroundStyle(.secondary)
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
    }
}
