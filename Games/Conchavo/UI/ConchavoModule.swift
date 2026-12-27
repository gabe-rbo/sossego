import ChimeKit
import ConchavoRules
import Foundation
import SuiteCore
import SuiteUI
import SwiftUI

public enum ConchavoModule: GameModule {
    public static let info = GameInfo(
        id: "conchavo",
        title: "Conchavo",
        tagline: "Diga que tem os aliados certos, mesmo sem ter, e seja o último de pé.",
        family: .cards,
        rules: [
            "Cada um começa com **dois aliados** escondidos. Quem perde os dois está fora. Vence quem sobrar.",
            "Na sua vez, faça **uma** coisa. Qualquer um pode **trabalhar** (+1), fazer uma **vaquinha** (+2) ou, por 7 moedas, armar um **escândalo**, que derruba um aliado de alguém sem defesa.",
            "As outras ações pedem um aliado. **Tesoureiro**: recebe 2 da mesa e 1 de alguém. **Jornalista**: paga 4 e derruba um aliado de alguém. **Malandro**: toma até 2 moedas. **Cartomante**: recebe 1, vê uma carta do monte e pode trocá-la por uma sua.",
            "Para barrar: o **Advogado** para uma denúncia contra você, a **Cartomante** para um golpe contra você e o **Malandro** para a vaquinha de qualquer um.",
            "**Ninguém precisa dizer a verdade.** Você pode agir ou barrar com um aliado que não tem.",
            "Qualquer um pode **duvidar**. Se era mentira, quem mentiu perde um aliado, a ação não acontece e o que pagou volta. Se era verdade, quem duvidou perde um aliado, e a carta mostrada volta ao monte em troca de outra.",
            "Quem barra uma denúncia fica com 2 das moedas pagas; quem barra uma vaquinha fica com 1.",
            "Com 10 moedas ou mais, o escândalo é obrigatório.",
            "Há 3 cartas de cada aliado, 15 no total. As que caem ficam à vista: conte-as antes de duvidar.",
        ],
        controls: [
            "Clique em uma ação. Se ela for contra alguém, clique depois em quem. **Blefe** marca o que você não tem.",
            "Quando alguém diz ter um aliado, escolha **Deixar passar**, **Duvidar** ou **Barrar**.",
            "Teclado: **1 a 7** escolhem a ação e depois o alvo, **Espaço** deixa passar, **D** duvida, **B** barra e **Esc** volta. Para perder ou trocar um aliado, **1** ou **2**.",
            "Os símbolos embaixo de cada adversário são os aliados que ele disse ter e que ninguém desmentiu.",
            "Se você ficar de fora, pode ver o resto da partida ou pular para o fim.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { ConchavoScreen(store: store) }
    public static func makeArtwork() -> some View { ConchavoArtwork() }
}

/// O computador, sem pressa: dá tempo de ler o que aconteceu antes de fazer algo novo. Deixar passar é rápido.
private struct PacedComputer: ComputerPlayer {
    typealias Rules = ConchavoRules

    let player: ConchavoComputer

    func chooseMove(
        from observation: ConchavoRules.Observation, seat: Seat, random: inout SeededGenerator
    ) throws -> ConchavoRules.Move {
        let move = try player.chooseMove(from: observation, seat: seat, random: &random)
        guard move != .pass else { return move }
        for _ in 0..<18 {
            try Task.checkCancellation()
            Thread.sleep(forTimeInterval: 0.05)
        }
        return move
    }
}

private struct ConchavoScreen: View {
    @State private var session: GameSession<ConchavoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    /// A conta do resto da partida, enquanto ela corre.
    @State private var ending: Task<Void, Never>?

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: ConchavoModule.info.id, store: store,
            computer: .players(pause: .milliseconds(220)) { state, options in
                // Fora da partida, a pessoa decide se quer ver o resto.
                // Em uma sala, a mesa não espera por quem saiu.
                guard state.isAlive(0) || RoomCenter.shared.isActive else { return [:] }
                let player = PacedComputer(player: ConchavoComputer(level: options.level))
                return Dictionary(uniqueKeysWithValues: (1..<options.players).map {
                    (Seat($0), player as any ComputerPlayer<ConchavoRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            ConchavoModule.info, session: session, backdrop: ConchavoStyle.backdrop,
            caption: caption, result: result,
            board: { state in
                ConchavoTableView(
                    state: state, canPlay: session.acceptsInput && state.decider == 0,
                    play: { session.play($0) }, finish: finish)
                    .id(session.match?.seed)
            },
            optionsForm: { ConchavoOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
            // Sair, voltar uma jogada ou começar outra partida: a conta do resto não serve mais.
            .onDisappear { ending?.cancel() }
            .onChange(of: session.state) { ending?.cancel() }
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: ConchavoRules.State, _ new: ConchavoRules.State) -> Cue? {
        let news = new.log.dropFirst(old.log.count)
        if news.contains(where: { if case .lost = $0 { true } else { false } }) { return .capture }
        return switch news.last {
        case .acted, .readFortune: .card
        case .blocked, .challenged: .turn
        case .succeeded: .stone
        case .stopped: .refuse
        case .lost, nil: nil
        }
    }

    /// Joga por todos até o fim e mostra no ritmo pedido.
    private func finish(slowly: Bool) {
        guard let state = session.state, let seed = session.match?.seed else { return }
        let level = state.options.level
        ending?.cancel()
        ending = Task {
            let moves = await offMain {
                var state = state, moves: [ConchavoRules.Move] = []
                var random = SeededGenerator(seed: seed ^ UInt64(state.log.count))
                let player = ConchavoComputer(level: level)
                while !Task.isCancelled, let seat = ConchavoRules.seatToMove(in: state),
                      let move = try? player.chooseMove(
                          from: ConchavoRules.observation(of: state, for: seat), seat: seat, random: &random),
                      let next = ConchavoRules.applying(move, to: state) {
                    moves.append(move)
                    state = next
                }
                return moves
            }
            guard !Task.isCancelled, session.state == state else { return }
            session.playAutomatically(moves, every: .milliseconds(slowly ? 420 : 8))
        }
    }

    private func caption(_ state: ConchavoRules.State) -> String {
        guard state.phase != .over else { return "Fim da partida" }
        return state.turn == 0 ? "Sua vez" : "Vez de \(name(state.turn))"
    }

    private func result(_ state: ConchavoRules.State, _: GameOutcome) -> GameResult {
        let winner = state.alive.first ?? 0
        let allies = state.hands[winner].roles.compactMap { $0?.withArticle }.joined(separator: " e ")
        return winner == 0
            ? GameResult("Você venceu", "Terminou com \(allies).", symbol: "crown.fill")
            : GameResult("\(name(winner)) venceu", "Tinha \(allies).", symbol: "flag.fill")
    }
}

private struct ConchavoOptionsForm: View {
    @Binding var options: ConchavoOptions

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(Array(ConchavoOptions.playerRange), id: \.self) { Text("\($0)").tag($0) }
        }
        LevelPicker($options.level)
        PresetPicker(selection: $options, presets: [("Clássica", .classic), ("Rápida", .quick), ("Sem prêmio por barrar", .dry)],
                     applying: { $0.with(rulesOf: $1) })
        Picker("Moedas no começo", selection: $options.startingCoins) {
            ForEach(Array(ConchavoOptions.coinRange), id: \.self) { Text("\($0)").tag($0) }
        }
        Picker("Cartas de cada aliado", selection: $options.copies) {
            ForEach(Array(ConchavoOptions.copyRange), id: \.self) { Text("\($0)").tag($0) }
        }
        Toggle("Escândalo obrigatório com 10 moedas", isOn: $options.forcedScandal)
        Toggle("Barrar denúncia rende 2 moedas", isOn: $options.paysLawyer)
        Toggle("Barrar vaquinha rende 1 moeda", isOn: $options.paysTrickster)
        if options.players == 2 { Toggle("Quem começa tem 1 moeda a menos", isOn: $options.handicapsStarter) }
    }
}
