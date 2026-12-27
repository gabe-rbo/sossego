import CanteiroRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum CanteiroModule: GameModule {
    public static let info = GameInfo(
        id: "canteiro",
        title: "Canteiro",
        tagline: "Plante canteiros de flores que só se tocam pela quina e ocupe o jardim.",
        family: .board,
        rules: [
            "Cada cor tem 21 formas, de um a cinco quadrados. Na sua vez, plante uma delas no jardim.",
            "A primeira forma de cada cor precisa cobrir a **casa de saída** dela.",
            "Depois, cada forma precisa encostar em outra da mesma cor **pela quina** e **nunca pelo lado**. Nas outras cores pode encostar à vontade.",
            "Quem não tem mais onde plantar **para**, e os outros continuam. A partida acaba quando todos param.",
            "Cada quadrado que sobra na mão vale **menos um ponto**. Plantar tudo dá **15 pontos**, e mais **5** se a última foi a de um quadrado.",
            "Em **Novo jogo** há quatro jeitos de jogar: cada um por si, em duplas, um contra um com duas cores cada e um contra um no jardim de 14 por 14.",
        ],
        controls: [
            "**Clique** em uma forma da mão e depois no jardim, ou **arraste** a forma até lá.",
            "**Roda do mouse** ou **R** gira, **F** vira no espelho e **Esc** larga a forma.",
            "No teclado, **Tab** ou **,** e **.** trocam de forma, as **setas** a levam e **Espaço** ou **Return** planta.",
            "Os losangos mostram as quinas abertas da sua cor. O botão **Mostrar quinas abertas**, na barra de ferramentas, liga e desliga.",
            "O pesponto branco marca o último canteiro de cada adversário.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { CanteiroScreen(store: store) }
    public static func makeArtwork() -> some View { CanteiroArtwork() }
}

private struct CanteiroScreen: View {
    @State private var session: GameSession<CanteiroRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)
    @AppStorage("canteiro.mostraQuinas") private var showsCorners = true

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: CanteiroModule.info.id, store: store,
            computer: .players(pause: .milliseconds(500)) { state, _ in
                guard let level = state.options.opponent.level else { return [:] }
                return Dictionary(uniqueKeysWithValues: state.computerSeats.map {
                    (Seat($0), CanteiroComputer(level: level))
                })
            }))
    }

    var body: some View {
        GameScaffold(
            CanteiroModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                CanteiroTable(state: state, session: session, showsCorners: showsCorners)
                    .id(session.match?.seed)
            },
            optionsForm: { CanteiroOptionsForm(options: $0) })
            .toolbar {
                ToolbarItem {
                    Toggle("Mostrar quinas abertas", systemImage: "square.on.square.dashed", isOn: $showsCorners)
                        .help(showsCorners ? "Esconder as quinas abertas" : "Mostrar as quinas abertas")
                }
            }
            .sounds(chimes, music: music, in: session, seat: session.state.flatMap { $0.options.opponent.level == nil ? nil : Seat($0.personSeat) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: CanteiroRules.State, _ new: CanteiroRules.State) -> Cue? {
        new.planted.count > old.planted.count ? .place : nil
    }

    private func caption(_ state: CanteiroState) -> String {
        if state.isOver { return "Fim de jogo" }
        let name = CanteiroFlower.all[state.turn].name
        guard let level = state.options.opponent.level else { return "Vez de \(name)" }
        let seat = state.options.table.seat(of: state.turn)
        if seat != state.personSeat, let person = state.roomName(ofSeat: seat) { return "Vez de \(person) · \(name)" }
        return state.computerSeats.contains(state.options.table.seat(of: state.turn))
            ? "\(name) está plantando · \(level.name)" : "Sua vez · \(name)"
    }

    private func result(_ state: CanteiroState, _: GameOutcome) -> GameResult {
        let table = state.options.table
        let isPersons = state.options.opponent.level == nil
        let mySide = table.team(of: state.personSeat)
        // Em duplas e com duas cores, o placar é por lado.
        let sides = table == .four ? 4 : 2
        func colors(of side: Int) -> String {
            (0..<state.colorCount).filter { table.team(of: table.seat(of: $0)) == side }
                .map { CanteiroFlower.all[$0].name }.joined(separator: " e ")
        }
        /// O nome da pessoa, na sala, ou as flores.
        func rival(_ side: Int) -> String { (table == .pairs ? nil : state.roomName(ofSeat: side)) ?? colors(of: side) }
        func signed(_ value: Int) -> String { value < 0 ? "−\(-value)" : "\(value)" }
        let scores = (0..<sides).map { side in
            let name = !isPersons && side == mySide ? (table == .pairs ? "Sua dupla" : "Você") : rival(side)
            return "\(name) \(signed(state.score(ofSeat: side)))"
        }
        // Linhas curtas, para os botões do aviso caberem na janela pequena.
        let message = table == .four
            ? scores.prefix(2).joined(separator: " · ") + "\n" + scores.dropFirst(2).joined(separator: " · ")
            : scores.joined(separator: "\n")
        let winners = Set((state.winners ?? []).map(table.team(of:))).sorted()
        if winners.count == sides { return GameResult("Empate", message, symbol: "equal.circle.fill") }
        let names = winners.map(isPersons ? colors(of:) : rival).joined(separator: ", ")
        if isPersons {
            return winners.count == 1
                ? GameResult("Vitória de \(names)", message, symbol: "crown.fill")
                : GameResult("Empate na frente", message, symbol: "equal.circle.fill")
        }
        if winners == [mySide] {
            return GameResult(table == .pairs ? "Sua dupla venceu" : "Você venceu", message, symbol: "crown.fill")
        }
        if winners.contains(mySide) { return GameResult("Empate na frente", message, symbol: "equal.circle.fill") }
        let title = winners.count > 1 || table == .twoColors ? "Você perdeu"
            : table == .pairs ? "Sua dupla perdeu" : "\(names) venceu"
        return GameResult(title, message, symbol: "flag.fill")
    }
}

/// Mede a janela e calcula, uma vez por posição, o que o tabuleiro precisa saber.
private struct CanteiroTable: View {
    let state: CanteiroState
    let session: GameSession<CanteiroRules>
    let showsCorners: Bool

    var body: some View {
        let facts = CanteiroFacts(state)
        GeometryReader { proxy in
            CanteiroBoard(facts: facts, session: session,
                          layout: CanteiroLayout(size: proxy.size, side: state.side), showsCorners: showsCorners)
        }
    }
}
