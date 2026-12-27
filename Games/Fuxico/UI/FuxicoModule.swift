import ChimeKit
import FuxicoRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum FuxicoModule: GameModule {
    public static let info = GameInfo(
        id: "fuxico",
        title: "Fuxico",
        tagline: "Junte retalhos franzidos dos cestos e costure a colcha mais caprichada.",
        family: .board,
        rules: [
            "Na sua vez, pegue **todos os fuxicos de uma cor** de um cesto. O resto do cesto vai para o centro.",
            "Também dá para pegar uma cor do **centro**. Quem pega primeiro do centro leva o **dedal**: abre a próxima rodada, mas o dedal ocupa um lugar no chão.",
            "Ponha os fuxicos em **uma linha**. A linha aceita uma cor só, e não aceita cor já costurada naquela fileira da colcha.",
            "O que não couber cai no **chão** e tira pontos. Você também pode mandar tudo para o chão.",
            "Quando cestos e centro esvaziam, cada linha cheia costura um fuxico na colcha. Ele vale **1 ponto**, ou o **tamanho das sequências** de fileira e coluna que completa.",
            "A partida acaba no fim da rodada em que alguém completa **uma fileira** (duas, na partida longa), ou na \(FuxicoTable.lastRound)ª rodada.",
            "Bônus finais: fileira **+\(FuxicoTable.rowBonus)**, coluna **+\(FuxicoTable.columnBonus)**, os cinco da mesma cor **+\(FuxicoTable.colorBonus)**.",
        ],
        controls: [
            "**Clique** em uma cor num cesto ou no centro e depois em uma linha ou no chão. Também dá para **arrastar**.",
            "Passe o mouse sobre uma linha para ver quantos entram e quantos caem.",
            "No teclado, **setas** e **Tab** escolhem cesto e cor, **1** a **5** escolhem a linha, **0** o chão, **Espaço** ou **Return** confirma e **Esc** volta.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { FuxicoScreen(store: store) }
    public static func makeArtwork() -> some View { FuxicoArtwork() }
}

/// Os lugares 1 a 3 são do computador ou, em uma sala, de quem entrou.
@MainActor var fuxicoNames: [String] { RoomNames.atTable(["Você", "Nair", "Bené", "Zefa"]) }

private struct FuxicoScreen: View {
    @State private var session: GameSession<FuxicoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.line)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: FuxicoModule.info.id, store: store,
            computer: .players(pause: .milliseconds(700)) { state, _ in
                Dictionary(uniqueKeysWithValues: (1..<state.options.players).map {
                    (Seat($0), FuxicoComputer(level: state.options.level))
                })
            }))
    }

    var body: some View {
        GameScaffold(
            FuxicoModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                GeometryReader { proxy in
                    FuxicoBoard(state: state, session: session,
                                layout: FuxicoLayout(size: proxy.size, players: state.options.players))
                }
                .id(session.match?.seed)
            },
            optionsForm: { FuxicoOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: FuxicoRules.State, _ new: FuxicoRules.State) -> Cue? {
        guard new.table.round == old.table.round else {
            return .complete(step: min(7, new.lastSewing.first?.sewn.count ?? 0))
        }
        return .place
    }

    /// O nível só interessa quando a vez é do computador.
    private func level(_ state: FuxicoState) -> String {
        RoomNames.name(state.table.turn) == nil ? " · \(state.options.level.name)" : ""
    }

    private func caption(_ state: FuxicoState) -> String {
        if state.table.isOver { return "Fim de jogo" }
        let round = "Rodada \(state.table.round)"
        return state.table.turn == 0 ? "Sua vez · \(round)"
            : "Vez de \(fuxicoNames[state.table.turn]) · \(round)" + level(state)
    }

    private func result(_ state: FuxicoState, _: GameOutcome) -> GameResult {
        let winners = state.winners ?? []
        let scores = (0..<state.options.players).map { "\(fuxicoNames[$0]) \(state.table.score($0))" }
        // Linhas curtas, para os botões do aviso caberem na janela pequena.
        let message = scores.count > 2
            ? scores.prefix(2).joined(separator: " · ") + "\n" + scores.dropFirst(2).joined(separator: " · ")
            : scores.joined(separator: "\n")
        if winners == [0] { return GameResult("Você venceu", message, symbol: "crown.fill") }
        if winners.count > 1 {
            let names = winners.map { fuxicoNames[$0] }
            let title = names.dropLast().joined(separator: ", ") + " e \(names.last!) empataram"
            return GameResult(title, message, symbol: "equal.circle.fill")
        }
        return GameResult("\(winners.first.map { fuxicoNames[$0] } ?? "") venceu", message, symbol: "flag.fill")
    }
}
