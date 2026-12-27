import ChimeKit
import LudoRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum LudoModule: GameModule {
    public static let info = GameInfo(
        id: "ludo",
        title: "Ludo",
        tagline: "Dê a volta no tabuleiro sem ser mandado de volta.",
        family: .board,
        rules: [
            "Leve todas as suas peças da base até a chegada, no centro. Vence quem levar todas primeiro.",
            "Na sua vez, lance o dado e ande com **uma** peça. Se alguma puder andar, é obrigatório.",
            "Para sair da base é preciso tirar **6** ou, na regra tradicional, também **1**. A peça sai para a casa colorida com um círculo. Quem tira 6 joga de novo.",
            "Parar em uma casa ocupada por outra cor **captura** a peça, que volta para a base. Nas casas com círculo e, se valer, nas com estrela, ninguém é capturado.",
            "**Torre:** duas peças da mesma cor na mesma casa. Conforme a opção, ninguém de fora pode parar nela, nem passar.",
            "Depois da volta, a peça entra na reta da sua cor, onde ninguém a alcança. Na regra tradicional, o que passar da chegada se anda para trás; na outra, só anda quem tirar o número certo ou menos.",
            "**Duplas:** a quatro, você joga com quem está na sua diagonal. Parceiros não se capturam, e quem termina passa a mover as peças do outro.",
        ],
        controls: [
            "Clique no dado ou na sua base para lançar, e na peça que vai andar. As que podem andar têm um anel.",
            "No teclado, **Espaço** lança o dado, as **setas** escolhem a peça e **Espaço** confirma.",
            "Na engrenagem, escolha se o jogo lança o dado sozinho e se move sozinho quando só há uma opção.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { LudoScreen(store: store) }
    public static func makeArtwork() -> some View { LudoArtwork() }
}

private struct LudoScreen: View {
    @State private var session: GameSession<LudoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.line)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: LudoModule.info.id, store: store,
            // O bastante para o dado rolar e a peça chegar.
            computer: .players(pause: .milliseconds(700)) { state, _ in
                guard !state.options.isShared else { return [:] }
                let player = LudoComputer(level: state.options.level)
                return Dictionary(uniqueKeysWithValues: (0..<state.options.players).filter { $0 != state.viewer }.map { (Seat($0), player) })
            }))
    }

    var body: some View {
        GameScaffold(
            LudoModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in LudoTable(state: state, session: session).id(session.match?.seed) },
            optionsForm: { LudoOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: session.state.flatMap { $0.options.isShared ? nil : Seat($0.viewer) }) { old, new in
                if new.rollCount > old.rollCount { return .dice }
                guard let trace = new.trace else { return nil }
                if !trace.captures.isEmpty { return .capture }
                return trace.to == LudoBoard.goal ? .complete(step: new.board.arrived(trace.seat) - 1) : .place
            }
    }

    private func caption(_ state: LudoState) -> String {
        guard state.winners.isEmpty else { return "Fim de jogo" }
        let seat = state.turn.seat
        guard let person = LudoText.person(seat, state) else { return "Vez das \(LudoText.color(seat, state))" }
        return seat == state.viewer ? "Sua vez, com as \(LudoText.color(seat, state))" : "Vez de \(person)"
    }

    private func result(_ state: LudoState, _: GameOutcome) -> GameResult {
        let isTeam = state.winners.count > 1
        if !state.options.isShared, state.winners.contains(state.viewer) {
            return GameResult("Você venceu", isTeam ? "Sua dupla levou todas as peças à chegada." : "Todas as suas peças chegaram.", symbol: "crown.fill")
        }
        let names = state.winners.map { LudoText.person($0, state) ?? "as \(LudoText.color($0, state))" }.joined(separator: " e ")
        let isPlural = isTeam || LudoText.person(state.winners[0], state) == nil
        let message = "\(names.prefix(1).uppercased() + names.dropFirst()) \(isPlural ? "levaram" : "levou") todas as peças à chegada."
        return state.options.isShared
            ? GameResult("Fim da corrida", message, symbol: "crown.fill")
            : GameResult("Você perdeu", message, symbol: "flag.fill")
    }
}

struct LudoOptionsForm: View {
    @Binding var options: LudoOptions

    private var players: Binding<Int> {
        Binding { options.players } set: {
            options.players = $0
            options = options.valid
        }
    }

    var body: some View {
        PresetPicker(selection: $options, presets: [("Tradicional", .traditional), ("Com estrelas", .stars), ("Rápida", .quick)],
                     applying: { current, preset in preset.seated(like: current) })
        Picker("Jogadores", selection: players) { ForEach(2...4, id: \.self) { Text("\($0)").tag($0) } }
        if options.players == 4 { Toggle("Em duplas", isOn: $options.hasTeams) }
        if !RoomCenter.shared.isActive {
            Picker("Adversários", selection: $options.isShared) {
                Text("Computador").tag(false)
                Text("Pessoas neste Mac").tag(true)
            }
            if !options.isShared { LevelPicker($options.level) }
        }
        Picker("Peças de cada um", selection: $options.pieces) { ForEach([2, 4], id: \.self) { Text("\($0)").tag($0) } }
        Picker("Sai da base com", selection: $options.exit) {
            Text("6").tag(LudoOptions.Exit.six)
            Text("1 ou 6").tag(LudoOptions.Exit.oneOrSix)
        }
        Picker("Passar da chegada", selection: $options.finish) {
            Text("Não anda").tag(LudoOptions.Finish.exact)
            Text("Volta o que sobrar").tag(LudoOptions.Finish.bounce)
        }
        Picker("Casas seguras", selection: $options.shelter) {
            Text("Só as saídas").tag(LudoOptions.Shelter.starts)
            Text("Saídas e estrelas").tag(LudoOptions.Shelter.startsAndStars)
        }
        Picker("Torre", selection: $options.tower) {
            Text("Não protege").tag(LudoOptions.Tower.weak)
            Text("Ninguém para nela").tag(LudoOptions.Tower.safe)
            Text("Ninguém passa").tag(LudoOptions.Tower.wall)
        }
        Toggle("Capturar dá outra jogada", isOn: $options.captureRollsAgain)
        Toggle("Chegar dá outra jogada", isOn: $options.arrivalRollsAgain)
        Toggle("Três 6 seguidos passam a vez", isOn: $options.threeSixesPass)
        Toggle("Três tentativas para sair", isOn: $options.hasThreeTries)
        Toggle("Começar com uma peça fora", isOn: $options.startsOutside)
    }
}
