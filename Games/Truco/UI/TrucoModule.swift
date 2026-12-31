import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import TrucoRules

public enum TrucoModule: GameModule {
    public static let info = GameInfo(
        id: "truco",
        title: "Truco",
        tagline: "Mineiro ou paulista: três cartas, muito blefe.",
        family: .cards,
        rules: [
            "Cada um recebe **três cartas** e joga uma por vaza. A carta mais alta leva a vaza, sem precisar seguir naipe. Quem faz **duas vazas** ganha a mão, e a partida vai a **12 pontos**.",
            "Da mais forte para a mais fraca: manilhas, 3, 2, A, K, J, Q, 7, 6, 5, 4. Fora as manilhas, naipe não conta e cartas iguais **empatam**.",
            "No **mineiro**, as manilhas são fixas: 4 de paus (zap), 7 de copas (copeta), ás de espadas (espadilha) e 7 de ouros (pica-fumo), nessa ordem.",
            "No **paulista**, vira-se uma carta: o valor seguinte ao dela é a manilha. Entre elas, paus ganha de copas, que ganha de espadas, que ganha de ouros.",
            "Empatou a primeira vaza, a seguinte decide. Empatou a segunda ou a terceira, ganha quem fez a primeira. Se as três empatarem, ninguém pontua.",
            "No mineiro a mão vale **2**. Na sua vez, você pode pedir **truco** (4), e depois **seis** (6), **dez** (10) e **doze** (12). No paulista: 1, 3, 6, 9 e 12.",
            "Quem recebe um pedido **aceita**, **aumenta** ou **corre**. Correndo, o outro lado ganha o que a mão valia antes. O mesmo lado não aumenta duas vezes seguidas.",
            "**Mão de dez** (de onze no paulista): o lado que está a uma mão da vitória vê também as cartas do parceiro e decide se joga. Jogar vale como truco, correr dá uma mão simples, e ninguém pode trucar.",
            "**Mão de ferro**: com os dois lados nesse placar, todos jogam sem ver as cartas, e quem ganhar leva a partida.",
            "Da segunda vaza em diante, uma carta pode ir **coberta**: não vale nada e ninguém descobre qual era.",
            "Em dupla, é você quem responde pelos dois. Melhor de três, outros valores, baralho limpo, três e meio e desempates estão nas opções de novo jogo.",
        ],
        controls: [
            "Clique em uma carta da mão, ou arraste até a mesa, para jogá-la.",
            "Os botões pedem truco, aceitam, correm e jogam a próxima carta coberta.",
            "Teclado: **1, 2 e 3** jogam a carta, ou **← →** e **Espaço**. **T** pede truco ou aumenta, **A** aceita, **C** corre, **V** cobre a próxima carta e **Return** começa a próxima mão.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { TrucoScreen(store: store) }
    public static func makeArtwork() -> some View { TrucoArtwork() }
}

private struct TrucoScreen: View {
    @State private var session: GameSession<TrucoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)
    @State private var showsHouseRules = false

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: TrucoModule.info.id, store: store,
            computer: .players(pause: .milliseconds(900)) { state, _ in
                let level = state.options.level
                return Dictionary(uniqueKeysWithValues: (1..<state.options.seatCount).map {
                    (Seat($0), TrucoComputer(level: level) as any ComputerPlayer<TrucoRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            TrucoModule.info, session: session, backdrop: Theme.felt,
            caption: caption,
            result: result,
            board: { state in
                TrucoTableView(state: state, canAct: session.acceptsInput) { session.play($0) }
                    .id(session.match?.seed)
            },
            optionsForm: { TrucoOptionsForm(options: $0, showsHouseRules: $showsHouseRules) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: TrucoRules.State, _ new: TrucoRules.State) -> Cue? {
        if new.handNumber != old.handNumber { return .shuffle }
        if let result = new.result, old.result == nil { return .complete(step: result.team == 0 ? 4 : 0) }
        func played(_ state: TrucoRules.State) -> Int { state.tricks.reduce(0) { $0 + $1.plays.count } }
        return played(new) > played(old) ? .card : .turn
    }

    private func caption(_ state: TrucoRules.State) -> String {
        let names = TrucoNames(state.options)
        var parts = ["\(names.team(0)) \(state.scores[0]) × \(state.scores[1]) \(names.team(1))"]
        if state.options.length == .bestOfThree { parts.append("Partidas \(state.games[0]) a \(state.games[1])") }
        if state.isIron { parts.append("Mão de ferro") } else if state.specialTeam != nil { parts.append(state.options.specialName) }
        if state.phase == .over {
            parts.append(state.isMatchOver ? "Fim da partida" : "Fim da mão")
        } else if let seat = TrucoRules.seatToMove(in: state)?.index {
            parts.append(names.turn(of: seat))
        }
        return parts.joined(separator: " · ")
    }

    private func result(_ state: TrucoRules.State, _: GameOutcome) -> GameResult {
        let score = state.options.length == .single ? "Placar final: \(state.scores[0]) a \(state.scores[1])."
            : "Partidas: \(state.games[0]) a \(state.games[1])."
        let isPairs = state.options.table == .pairs
        return state.winner == 0
            ? GameResult(isPairs ? "Vocês venceram" : "Você venceu", score, symbol: "crown.fill")
            : GameResult(isPairs ? "Vocês perderam" : "Você perdeu", score, symbol: "flag.fill")
    }
}
