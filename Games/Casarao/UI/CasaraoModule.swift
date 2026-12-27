import CasaraoRules
import ChimeKit
import Foundation
import SuiteCore
import SuiteUI
import SwiftUI

public enum CasaraoModule: GameModule {
    public static let info = GameInfo(
        id: "casarao",
        title: "Sumiço no Casarão",
        tagline: "Descubra quem levou a coruja de prata, com o quê e onde a escondeu.",
        family: .board,
        rules: [
            "A coruja de prata sumiu. Das 21 cartas (6 pessoas, 6 objetos e 9 cômodos), uma de cada tipo fica escondida: é a **resposta**. As outras são repartidas.",
            "Na sua vez, ande até a soma dos dados. Entrar em um cômodo termina a caminhada, e cada **túnel** leva direto a outro cômodo.",
            "Em um cômodo, **pergunte** por uma pessoa e um objeto. O cômodo da pergunta é aquele em que você está, e a pessoa citada vai para lá.",
            "Os outros respondem na ordem. Quem não tem nenhuma das três cartas passa. O primeiro que tiver mostra **uma** delas, só para quem perguntou.",
            "Quem foi trazido a um cômodo por uma pergunta pode ficar e perguntar ali. Com a opção ligada, qualquer um pode ficar.",
            "Quando souber a resposta, **acuse**, em qualquer momento da sua vez. Acertou, venceu. Errou, você só responde às perguntas dos outros.",
            "Se todos os outros errarem, quem sobrar vence.",
        ],
        controls: [
            "Clique em um cômodo ou ladrilho azul para andar, nas pistas para perguntar e no caderno para anotar **não**, **sim** ou **dúvida**.",
            "Teclado: **1 a 9** vão a um cômodo, **setas** e **Return** andam pelo corredor, **Espaço** fica ou passa a vez.",
            "Para perguntar, o número da pessoa, o do objeto e **Return**; **N** não pergunta. **A** acusa, **Delete** desfaz uma escolha e **Esc** volta. Para mostrar uma carta, o número dela.",
            "**P** abre todas as perguntas. Na janela estreita, **C** troca o mapa pelo caderno.",
            "No caderno, um ponto laranja marca as cartas de uma pergunta a que a pessoa respondeu sem você ver.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { CasaraoScreen(store: store) }
    public static func makeArtwork() -> some View { CasaraoArtwork() }
}

/// O computador, com tempo para a mesa ler cada resposta. O tempo depende só da etapa, nunca de quantas cartas ele
/// podia mostrar.
private struct PacedComputer: ComputerPlayer {
    typealias Rules = CasaraoRules

    let player: CasaraoComputer

    func chooseMove(
        from observation: CasaraoRules.Observation, seat: Seat, random: inout SeededGenerator
    ) throws -> CasaraoRules.Move {
        let move = try player.chooseMove(from: observation, seat: seat, random: &random)
        let steps = switch observation.table.phase {
        case .walk: 6
        case .ask: 10
        case .answer: 20
        default: 26
        }
        for _ in 0..<steps {
            try Task.checkCancellation()
            Thread.sleep(forTimeInterval: 0.05)
        }
        return move
    }
}

private struct CasaraoScreen: View {
    @State private var session: GameSession<CasaraoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    /// A conta do resto da partida, enquanto ela corre.
    @State private var ending: Task<Void, Never>?

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: CasaraoModule.info.id, store: store,
            computer: .players(pause: .milliseconds(300)) { state, options in
                // Quem errou a acusação decide se quer ver o resto. Em uma sala, a mesa não espera.
                guard !state.isOut[0] || RoomCenter.shared.isActive else { return [:] }
                let player = PacedComputer(player: CasaraoComputer(level: options.level))
                return Dictionary(uniqueKeysWithValues: (1..<options.players).map {
                    (Seat($0), player as any ComputerPlayer<CasaraoRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            CasaraoModule.info, session: session, backdrop: CasaraoStyle.backdrop,
            caption: { $0.phase == .over ? "Caso encerrado" : $0.turnTitle($0.turn) }, result: result,
            board: { state in
                CasaraoTableView(
                    state: state, seed: session.match?.seed ?? 0, canPlay: session.acceptsInput && state.decider == 0,
                    play: { session.play($0) }, finish: finish)
                    .id(session.match?.seed)
            },
            optionsForm: { CasaraoOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
            // Sair, voltar uma jogada ou começar outra partida: a conta do resto não serve mais.
            .onDisappear { ending?.cancel() }
            .onChange(of: session.state) { ending?.cancel() }
    }

    /// O som de uma jogada, só com o que está à vista de todos.
    private func cue(_ old: CasaraoRules.State, _ new: CasaraoRules.State) -> Cue? {
        if new.log.count > old.log.count, let event = new.log.last {
            return switch event {
            case .walked: .slide
            case .stayed: .select
            case .asked: .place
            case .showed: .card
            case .accused: .capture
            }
        }
        return new.turn == 0 && old.turn != 0 ? .dice : nil
    }

    /// Joga por todos até o fim e mostra no ritmo pedido.
    private func finish(slowly: Bool) {
        guard let state = session.state, let seed = session.match?.seed else { return }
        let level = state.options.level
        ending?.cancel()
        ending = Task {
            let moves = await offMain {
                var state = state, moves: [CasaraoRules.Move] = []
                var random = SeededGenerator(seed: seed ^ UInt64(state.log.count))
                let player = CasaraoComputer(level: level)
                while !Task.isCancelled, let seat = CasaraoRules.seatToMove(in: state),
                      let move = try? player.chooseMove(
                          from: CasaraoRules.observation(of: state, for: seat), seat: seat, random: &random),
                      let next = CasaraoRules.applying(move, to: state) {
                    moves.append(move)
                    state = next
                }
                return moves
            }
            guard !Task.isCancelled, session.state == state else { return }
            session.playAutomatically(moves, every: .milliseconds(slowly ? 700 : 8))
        }
    }

    private func result(_ state: CasaraoRules.State, _: GameOutcome) -> GameResult {
        let winner = state.winner ?? 0, answer = "Foi \(state.solution?.phrase ?? "")."
        // Quem sobrou venceu sem acusar.
        let isAlone = state.isOut.count { !$0 } == 1 && state.accusations.last?.seat != winner
        return winner == 0
            ? GameResult(isAlone ? "Só você não errou" : "Caso resolvido", answer, symbol: "magnifyingglass.circle.fill")
            : GameResult("\(state.name(winner)) \(isAlone ? "venceu" : "resolveu o caso")", answer, symbol: "flag.fill")
    }
}

private struct CasaraoOptionsForm: View {
    @Binding var options: CasaraoOptions

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(Array(CasaraoOptions.playerRange), id: \.self) { Text("\($0)").tag($0) }
        }
        LevelPicker($options.level)
        Picker("Caderno", selection: $options.notebook) {
            Text("Só as suas cartas").tag(CasaraoOptions.Notebook.blank)
            Text("O que você viu e ouviu").tag(CasaraoOptions.Notebook.facts)
            Text("Também as conclusões").tag(CasaraoOptions.Notebook.deductions)
        }
        Picker("Andar", selection: $options.walking) {
            Text("Com dois dados").tag(CasaraoOptions.Walking.dice)
            Text("Para qualquer cômodo").tag(CasaraoOptions.Walking.free)
        }
        Toggle("Dá para ficar no mesmo cômodo", isOn: $options.canStay)
        if options.walking == .dice { Toggle("Túneis entre os cômodos", isOn: $options.hasPassages) }
    }
}
