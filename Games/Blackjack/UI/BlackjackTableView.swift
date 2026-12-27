import BlackjackRules
import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// A mesa, os botões e o teclado.
struct BlackjackTableView: View {
    let state: BlackjackRules.State
    /// O jogador pode agir agora (não há computador pensando nem jogo sendo criado).
    let canAct: Bool
    let play: (BlackjackRules.Move) -> Bool

    /// Fica de uma rodada para a outra.
    @State private var amount = 50
    @FocusState private var isFocused: Bool

    private var isMine: Bool { canAct && (state.phase == .over || state.turn == 0) }
    private var limit: Int { BlackjackRules.maxBet(in: state) }
    private var bet: Int { max(BlackjackOptions.minBet, min(limit, amount)) }

    var body: some View {
        GeometryReader { proxy in
            let layout = BlackjackLayout(state: state, size: proxy.size)
            ZStack(alignment: .topLeading) {
                CardTable(
                    metrics: layout.metrics, placements: layout.placements,
                    zones: [CardZone(0, frame: layout.shoe, label: "Sapato")],
                    lift: { _ in [] }, canDrop: { _, _ in false }, onDrop: { _, _ in },
                    onTapCard: { card in
                        isFocused = true
                        if state.shoe.contains(card) { send(.hit) }
                    },
                    onTapZone: { _ in isFocused = true })
                BlackjackOverlays(state: state, layout: layout)
                status.placed(in: layout.status)
                controls.placed(in: layout.controls)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onChange(of: state.hint) { _, hint in AccessibilityNotification.Announcement(hint).post() }
    }

    // MARK: Jogadas

    private func send(_ move: BlackjackRules.Move) {
        guard isMine, BlackjackRules.applying(move, to: state) != nil else { return }
        _ = play(move)
    }

    private func change(by delta: Int) {
        guard isMine, state.phase == .bet else { return }
        amount = max(BlackjackOptions.minBet, min(limit, bet + delta))
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .leftArrow: change(by: -10)
        case .rightArrow: change(by: 10)
        case .downArrow: change(by: -100)
        case .upArrow: change(by: 100)
        // Segurar uma tecla só serve para mudar a aposta.
        case _ where press.phase == .repeat: return .handled
        case .return:
            switch state.phase {
            case .bet: send(.bet(bet))
            case .over where !state.isMatchOver: send(.nextRound)
            default: return .ignored
            }
        default:
            switch press.characters.lowercased() {
            case "p": send(.hit)
            case "f": send(.stand)
            case "d": send(.double)
            case "v": send(.split)
            case "x": send(.surrender)
            case "s": send(.insure(true))
            case "n": send(.insure(false))
            default: return .ignored
            }
        }
        return .handled
    }

    // MARK: Frase e botões

    private var status: some View {
        Text(state.hint)
            .font(.system(size: 13, weight: isMine ? .semibold : .regular))
            .foregroundStyle(isMine ? Theme.ink : Theme.quietInk)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if state.phase == .over {
                    if !state.isMatchOver {
                        Button("Próxima rodada") { send(.nextRound) }
                            .buttonStyle(.glassProminent)
                            .disabled(!canAct)
                            .help("Próxima rodada (Return)")
                    }
                } else if isMine {
                    switch state.phase {
                    case .bet: betting
                    case .insurance:
                        if BlackjackRules.canInsure(in: state) {
                            Button("Seguro por \(state.players[0].bet! / 2)") { send(.insure(true)) }.help("Fazer o seguro (S)")
                        }
                        Button("Sem seguro") { send(.insure(false)) }
                            .buttonStyle(.glassProminent)
                            .help("Recusar o seguro (N)")
                    default: deciding
                    }
                }
            }
            .buttonStyle(.glass)
        }
    }

    /// O sinal dentro de um texto dá a todos os botões a altura da linha: sozinho, o de menos é bem mais baixo que o de mais.
    @ViewBuilder private var betting: some View {
        Button { change(by: -10) } label: { Text(Image(systemName: "minus")) }
            .accessibilityLabel("Menos 10")
            .disabled(bet <= BlackjackOptions.minBet)
            .help("Menos 10 (←)")
        Text("\(bet)")
            .foregroundStyle(Theme.ink)
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .frame(width: 44)
        Button { change(by: 10) } label: { Text(Image(systemName: "plus")) }
            .accessibilityLabel("Mais 10")
            .disabled(bet >= limit)
            .help("Mais 10 (→)")
        Button("+100") { change(by: 100) }.help("Mais 100 (↑)")
        Button("Máximo") { change(by: limit) }.help("A maior aposta possível, \(limit)")
        Button("Apostar") { send(.bet(bet)) }
            .buttonStyle(.glassProminent)
            .help("Apostar (Return)")
    }

    @ViewBuilder private var deciding: some View {
        Button("Pedir") { send(.hit) }.help("Pedir mais uma carta (P)")
        Button("Parar") { send(.stand) }.help("Ficar com o que tem (F)")
        if BlackjackRules.canDouble(in: state) { Button("Dobrar") { send(.double) }.help("Dobrar a aposta e receber só mais uma carta (D)") }
        if BlackjackRules.canSplit(in: state) { Button("Dividir") { send(.split) }.help("Dividir o par em duas mãos (V)") }
        if BlackjackRules.canSurrender(in: state) { Button("Desistir") { send(.surrender) }.help("Desistir e perder só metade (X)") }
    }
}
