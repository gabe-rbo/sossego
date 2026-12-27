import ChimeKit
import DamasChinesasRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum DamasChinesasModule: GameModule {
    public static let info = GameInfo(
        id: "damas-chinesas",
        title: "Damas chinesas",
        tagline: "Atravesse a estrela pulando de peça em peça.",
        family: .board,
        rules: [
            "Leve todas as suas peças para a **ponta oposta** da estrela. Vence quem chegar primeiro.",
            "Na sua vez, mexa uma peça: **um passo** para uma casa vizinha vazia, em qualquer direção, ou **um pulo** por cima de uma peça vizinha, sua ou dos outros, para a casa vazia logo atrás dela.",
            "Depois de um pulo, a mesma peça pode continuar pulando enquanto houver como, e parar quando quiser. Nada é capturado.",
            "Dá para passar pulando pelas pontas dos outros, mas não terminar a jogada nelas. Peça que chegou ao destino não sai mais dele, só se ajeita lá dentro.",
            "Se o seu destino encher e houver peças dos outros nele, conta como completo, desde que ao menos uma seja sua. Assim ninguém ganha ficando parado em casa.",
            "**Duplas:** com 4 ou 6 pessoas, você joga com quem está na ponta oposta, e a dupla vence quando os dois completarem o destino.",
            "**Pulo longo:** pode-se pular uma peça distante, caindo à mesma distância do outro lado, se as outras casas do caminho estiverem vazias.",
            "Depois de 200 rodadas sem vencedor, é empate.",
            "**Dica:** monte escadas no meio do tabuleiro e não deixe nenhuma peça para trás.",
        ],
        controls: [
            "Clique em uma peça e depois em uma das casas marcadas, ou arraste a peça até lá.",
            "No teclado, use as **setas** e **Espaço**. **Esc** solta a peça.",
            "Em cada ponta, o fundo tem a cor de quem sai dela, e o contorno, a de quem precisa chegar lá.",
            "A linha mostra o caminho das últimas jogadas, e o anel, de onde cada peça saiu.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { DamasChinesasScreen(store: store) }
    public static func makeArtwork() -> some View { StarArtwork() }
}

private struct DamasChinesasScreen: View {
    @State private var session: GameSession<DamasChinesasRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: DamasChinesasModule.info.id, store: store,
            // O bastante para ver a peça de um andar antes da do outro.
            computer: .players(pause: .milliseconds(750)) { state, _ in
                guard let level = state.options.opponent.level else { return [:] }
                let player = StarComputer(level: level)
                return Dictionary(uniqueKeysWithValues: (0..<state.players).filter { $0 != state.viewer }.map { (Seat($0), player) })
            }))
    }

    var body: some View {
        GameScaffold(
            DamasChinesasModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in StarTable(state: state, session: session).id(session.match?.seed) },
            optionsForm: { StarOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: session.state.flatMap { StarText.isSolo($0) ? Seat($0.viewer) : nil }) { old, new in
                guard let last = new.lastMove, new.moveCount > old.moveCount else { return nil }
                if new.arrived(last.seat) > old.arrived(last.seat) { return .complete(step: new.arrived(last.seat) - 1) }
                return last.isHop ? .place : .slide
            }
    }

    private func caption(_ state: StarState) -> String {
        guard state.ending == nil else { return "Fim de jogo" }
        guard let person = StarText.person(state.turn, state) else { return "Vez das \(StarText.color(state.turn))" }
        return state.turn == state.viewer ? "Sua vez, com as \(StarText.color(state.turn))" : "Vez de \(person)"
    }

    private func result(_ state: StarState, _: GameOutcome) -> GameResult {
        guard case .won(let seats) = state.ending else {
            return GameResult("Empate", "Ninguém completou o destino a tempo.", symbol: "equal.circle.fill")
        }
        let isTeam = seats.count > 1
        let rounds = "em \((state.moveCount + state.players - 1) / state.players) rodadas"
        if StarText.isSolo(state), seats.contains(state.viewer) {
            return GameResult("Você venceu", (isTeam ? "Sua dupla chegou" : "Você chegou") + " primeiro, \(rounds).", symbol: "crown.fill")
        }
        let names = seats.map { StarText.person($0, state) ?? "as \(StarText.color($0))" }.joined(separator: " e ")
        let message = "\(names.prefix(1).uppercased() + names.dropFirst()) \(isTeam || StarText.person(seats[0], state) == nil ? "chegaram" : "chegou") primeiro, \(rounds)."
        return StarText.isSolo(state)
            ? GameResult("Você perdeu", message, symbol: "flag.fill")
            : GameResult("Fim da corrida", message, symbol: "crown.fill")
    }
}

struct StarOptionsForm: View {
    @Binding var options: DamasChinesasRules.Options
    /// Guardado para voltar ao mesmo nível depois de passar por "Neste Mac".
    @State private var lastLevel = ComputerLevel.casual

    private var players: Binding<Int> {
        Binding { options.players } set: {
            options.players = $0
            options = options.valid
        }
    }

    var body: some View {
        Picker("Jogadores", selection: players) { ForEach([2, 3, 4, 6], id: \.self) { Text("\($0)").tag($0) } }
        if options.players >= 4 { Toggle("Em duplas", isOn: $options.hasTeams) }
        if options.players == 2 {
            Picker("Peças de cada um", selection: $options.pieces) { ForEach([10, 15], id: \.self) { Text("\($0)").tag($0) } }
        }
        if !RoomCenter.shared.isActive {
            Picker("Adversários", selection: Binding { options.opponent.level != nil } set: {
                if let level = options.opponent.level { lastLevel = level }
                options.opponent = $0 ? .computer(lastLevel) : .person
            }) {
                Text("Computador").tag(true)
                Text("Pessoas neste Mac").tag(false)
            }
            if options.opponent.level != nil {
                LevelPicker(Binding { options.opponent.level ?? lastLevel } set: { options.opponent = .computer($0) })
            }
        }
        Picker("Quem começa", selection: $options.starter) {
            Text(RoomCenter.shared.isActive ? "Quem abriu a sala" : options.opponent.level == nil ? "Vermelhas" : "Você")
                .tag(DamasChinesasRules.Starter.first)
            Text("Sortear").tag(DamasChinesasRules.Starter.random)
        }
        Toggle("Pulo longo", isOn: $options.hasLongHops)
        Toggle("Parar nas pontas dos outros", isOn: $options.canRestAnywhere)
        Toggle("Sair do destino", isOn: $options.canLeaveGoal)
        Toggle("Destino bloqueado conta", isOn: $options.countsBlockedGoal)
    }
}
