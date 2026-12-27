import GamaoRules
import SuiteUI
import SwiftUI

/// Placar, casas que faltam, dado de dobrar e as jogadas recentes.
struct GamaoSidePanel: View {
    let state: GamaoState
    let history: [GamaoTurnRecord]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(GamaoText.match(state)).font(.headline)
            player(.dark)
            player(.light)
            if GamaoText.usesCube(state) {
                Divider()
                Text(GamaoText.cube(state)).font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            recent
        }
    }

    private func player(_ player: GamaoPlayer) -> some View {
        let isTurn = state.winner == nil && state.phase != .between && state.turn == player
        let pips = GamaoText.pips(state.board.pips(player))
        return HStack(spacing: 8) {
            GamaoChecker(player: player).frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(player.name).font(.headline).underline(isTurn)
                Text(player == .dark ? RoomNames.opponent ?? state.opponent.level?.name ?? pips : pips)
                    .font(.callout).foregroundStyle(Theme.quietInk)
                if player == .dark, state.opponent.level != nil {
                    Text(pips).font(.callout).foregroundStyle(Theme.quietInk)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                let score = state.score[player.seat.index]
                Text("\(score)").font(.title2.monospacedDigit().weight(.semibold))
                Text(score == 1 ? "ponto" : "pontos").font(.caption).foregroundStyle(Theme.quietInk)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var recent: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(history) { turn in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            GamaoChecker(player: turn.player).frame(width: 11, height: 11)
                            Text(turn.text)
                                .fontWeight(turn.id == history.last?.id ? .semibold : .regular)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(turn.player.name): \(turn.text)")
                        .id(turn.id)
                    }
                }
                .font(.callout.monospacedDigit())
            }
            .onChange(of: history.last?.text, initial: true) {
                if let last = history.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Jogadas recentes")
    }
}

/// O mesmo, em uma faixa, quando não há espaço para o painel.
struct GamaoScoreStrip: View {
    let state: GamaoState

    var body: some View {
        HStack(spacing: 8) {
            player(.light)
            Spacer(minLength: 4)
            VStack(spacing: 0) {
                Text(GamaoText.match(state)).font(.callout.weight(.semibold))
                if GamaoText.usesCube(state) {
                    Text(GamaoText.cube(state)).font(.caption).foregroundStyle(Theme.quietInk)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            player(.dark)
        }
    }

    private func player(_ player: GamaoPlayer) -> some View {
        HStack(spacing: 6) {
            GamaoChecker(player: player).frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(player == .dark ? RoomNames.opponent ?? player.name : player.name): \(state.score[player.seat.index])").font(.callout.weight(.semibold).monospacedDigit())
                Text(GamaoText.pips(state.board.pips(player))).font(.caption.monospacedDigit()).foregroundStyle(Theme.quietInk)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// Frases usadas em mais de um lugar.
enum GamaoText {
    static func points(_ count: Int) -> String { count == 1 ? "1 ponto" : "\(count) pontos" }

    static func pips(_ count: Int) -> String { count == 1 ? "falta 1 casa" : "faltam \(count) casas" }

    static func match(_ state: GamaoState) -> String {
        state.isCrawford ? "Jogo de Crawford · até \(state.scoring.target)" : "Partida até \(points(state.scoring.target))"
    }

    static func usesCube(_ state: GamaoState) -> Bool { state.scoring.usesCube && state.scoring.target > 1 }

    static func cube(_ state: GamaoState) -> String {
        if state.isCrawford { return "Sem dobrar neste jogo" }
        guard let owner = state.cubeOwner else { return "Dado de dobrar no meio" }
        return "Dado em \(state.cube), das \(owner.name.lowercased())"
    }

    static func kind(_ kind: GamaoState.GameEnd.Kind) -> String {
        switch kind {
        case .declined: "desistência do dobro"
        case .single: "vitória simples"
        case .gammon: "gammon"
        case .backgammon: "backgammon"
        }
    }
}
