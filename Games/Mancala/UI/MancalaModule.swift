import ChimeKit
import MancalaRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum MancalaModule: GameModule {
    public static let info = GameInfo(
        id: "mancala",
        title: "Mancala",
        tagline: "Semeie de casa em casa e encha o seu armazém.",
        family: .board,
        rules: [
            "Cada lado tem seis casas e um **armazém**, à direita de quem joga. O sul começa.",
            "Na sua vez, escolha uma casa sua. As sementes dela são postas uma a uma nas covas seguintes, em sentido anti-horário, passando pelo seu armazém e pulando o do adversário.",
            "Se a última semente cair no **seu armazém**, você joga de novo.",
            "Se ela cair em uma **casa sua que estava vazia** e houver sementes na casa da frente, você guarda a semente e todas as da frente.",
            "A partida acaba quando um dos lados fica sem sementes nas casas. As que sobraram vão para o armazém do dono delas, e vence quem tiver mais.",
            "**Dica:** uma casa com tantas sementes quanto a distância até o armazém dá outra jogada. Encadear várias é o melhor do jogo.",
            "**Regras ajustáveis:** quantas sementes há em cada casa, se vale jogar de novo, se a captura vale mesmo com a casa da frente vazia e quem fica com as sobras.",
        ],
        controls: [
            "Clique em uma casa sua para semear. As que você pode usar têm a borda clara.",
            "Ao passar o ponteiro, um anel tracejado mostra onde cairia a última semente.",
            "No teclado, aperte de **1** a **6**, da esquerda para a direita, ou use as **setas** e **Espaço**.",
            "Um clique durante a semeadura mostra logo o resultado.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { MancalaScreen(store: store) }
    public static func makeArtwork() -> some View { MancalaArtwork() }
}

private struct MancalaScreen: View {
    @State private var session: GameSession<MancalaRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.line)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: MancalaModule.info.id, store: store,
            computer: .players(pause: .milliseconds(1000)) { state, _ in
                guard case .computer(let level) = state.opponent, let seat = state.computerSeat else { return [:] }
                return [seat: MancalaComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            MancalaModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in MancalaTable(state: state, session: session).id(session.match?.seed) },
            optionsForm: { MancalaOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: session.state?.computerSeat.map { Seat(1 - $0.index) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: MancalaRules.State, _ new: MancalaRules.State) -> Cue? {
        guard let house = new.lastMove else { return nil }
        return old.position.trace(of: house).captured.isEmpty ? .stone : .capture
    }

    private func caption(_ state: MancalaState) -> String {
        if state.position.isOver { return "Fim de jogo" }
        let side = state.position.sideToMove
        if state.computerSeat == nil { return state.playsAgain ? "\(side.name) joga de novo" : "Vez do \(side.name.lowercased())" }
        if side == state.humanSide { return state.playsAgain ? "Você joga de novo" : "Sua vez" }
        return state.playsAgain ? "\(RoomNames.opponent ?? "O computador") joga de novo" : RoomNames.opponentTurn
    }

    private func result(_ state: MancalaState, _: GameOutcome) -> GameResult {
        let mine = state.computerSeat == nil ? MancalaSide.south : state.humanSide
        let score = "\(state.position.store(of: mine)) a \(state.position.store(of: mine.opposite))"
        guard let winner = state.winner else {
            return GameResult("Empate", "Cada lado guardou \(quantity(state.position.store(of: mine), "semente", "sementes")).", symbol: "equal.circle.fill")
        }
        if state.computerSeat == nil {
            let points = "\(state.position.store(of: winner)) a \(state.position.store(of: winner.opposite))"
            return GameResult("Vitória do \(winner.name.lowercased())", "Placar final: \(points).", symbol: "crown.fill")
        }
        return winner == state.humanSide
            ? GameResult("Você venceu", "Placar final: \(score).", symbol: "crown.fill")
            : GameResult("Você perdeu", "Placar final: \(score).", symbol: "flag.fill")
    }
}

struct MancalaOptionsForm: View {
    @Binding var options: MancalaRules.Options
    @State private var showsRules = false

    var body: some View {
        Picker("Sementes por casa", selection: $options.rules.seeds) {
            ForEach(MancalaRuleSet.seedCounts, id: \.self) { Text("\($0)").tag($0) }
        }
        OpponentPicker($options.opponent)
        if options.opponent.level != nil {
            Picker("Quem começa", selection: $options.starter) {
                ForEach(MancalaRules.SideChoice.allCases, id: \.self) {
                    Text($0 == .second && RoomCenter.shared.isActive ? "Quem entrar" : $0.name).tag($0)
                }
            }
        }
        // Em um popover próprio: a janela de opções não cresce depois de aberta.
        LabeledContent("Regras") {
            Button("Ajustar…") { showsRules = true }
                .popover(isPresented: $showsRules, arrowEdge: .leading) { MancalaRulesForm(rules: $options.rules) }
        }
    }
}

struct MancalaRulesForm: View {
    @Binding var rules: MancalaRuleSet

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras").font(.headline)
            Toggle("Terminar no armazém dá outra jogada", isOn: $rules.givesExtraTurn)
            Toggle("Capturar mesmo com a casa da frente vazia", isOn: $rules.capturesAgainstEmpty)
            Picker("Sobras no fim ficam com", selection: $rules.sweep) {
                ForEach(MancalaRuleSet.Sweep.allCases, id: \.self) { Text($0.name).tag($0) }
            }
        }
        .fixedSize()
        .padding(16)
    }
}

/// O tabuleiro entre os nomes de quem joga.
private struct MancalaTable: View {
    let state: MancalaState
    let session: GameSession<MancalaRules>

    @State private var sower = MancalaSower()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let bar: CGFloat = 46

    var body: some View {
        GeometryReader { proxy in
            let tall = proxy.size.height - 2 * (Self.bar + 14)
            let cell = max(20, min(150, proxy.size.width / MancalaLayout.columns, tall / MancalaLayout.rows).rounded(.down))
            // Quem está jogando contra o computador fica embaixo.
            let bottom = state.computerSeat == nil ? MancalaSide.south : state.humanSide
            let layout = MancalaLayout(cell: cell, bottom: bottom)
            VStack(spacing: 14) {
                player(bottom.opposite)
                MancalaBoard(state: state, session: session, sower: sower, layout: layout)
                player(bottom)
            }
            .frame(width: layout.size.width)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: session.match?.cursor, initial: true) { sower.follow(session.match, animates: !reduceMotion) }
        .onDisappear { sower.skip() }
    }

    private func player(_ side: MancalaSide) -> some View {
        let isTurn = !state.position.isOver && state.position.sideToMove == side
        let role = state.opponent.level.map { side == state.humanSide ? "Você" : RoomNames.opponent ?? $0.name } ?? side.name
        // O que está na tela, que durante a semeadura vem um pouco atrás da partida.
        let count = sower.pits[side.store].count, half = state.position.rules.seeds * 6
        return HStack(spacing: 10) {
            Text(role).font(.title3.weight(.semibold))
            Spacer()
            Text(count > half ? "Já tem mais da metade" : "Faltam \(half + 1 - count) para vencer")
                .font(.callout).foregroundStyle(Theme.quietInk).monospacedDigit()
                .opacity(state.position.isOver ? 0 : 1)
        }
        .padding(.horizontal, 14)
        .frame(height: Self.bar)
        .background(Theme.selection.opacity(isTurn ? 0.16 : 0), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection.opacity(isTurn ? 0.9 : 0), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([role, "\(quantity(count, "semente", "sementes")) no armazém", isTurn ? "joga agora" : nil] as [String?])
            .compactMap(\.self).joined(separator: ", "))
    }
}
