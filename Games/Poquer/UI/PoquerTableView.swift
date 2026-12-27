import CardCore
import CardUI
import PoquerRules
import SuiteUI
import SwiftUI

/// A mesa, os botões e o teclado.
struct PoquerTableView: View {
    let state: PoquerRules.State
    /// O jogador pode agir agora (não há computador pensando nem jogo sendo criado).
    let canAct: Bool
    let play: (PoquerRules.Move) -> Bool

    /// Para quanto levar a aposta. `nil` é a menor permitida.
    @State private var amount: Int?
    @FocusState private var isFocused: Bool

    private var isMine: Bool { canAct && (state.isOver || state.turn == 0) }
    private var range: ClosedRange<Int>? { isMine && !state.isOver ? PoquerRules.raiseRange(in: state) : nil }
    private var target: Int { range.map { max($0.lowerBound, min($0.upperBound, amount ?? $0.lowerBound)) } ?? 0 }
    private var all: Int { state.players[0].bet + state.players[0].chips }

    var body: some View {
        GeometryReader { proxy in
            let layout = PoquerLayout(state: state, size: proxy.size)
            ZStack(alignment: .topLeading) {
                PoquerOverlays.Slots(layout: layout, count: state.board.count)
                CardTable(
                    metrics: layout.metrics, placements: layout.placements, zones: [] as [CardZone<Int>],
                    lift: { _ in [] }, canDrop: { _, _ in false }, onDrop: { _, _ in },
                    onTapCard: { _ in isFocused = true }, onTapZone: { _ in isFocused = true })
                PoquerOverlays(state: state, layout: layout)
                status.placed(in: layout.status)
                controls.placed(in: layout.controls)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onChange(of: state.events.count) { amount = nil }
        .onChange(of: state.hint) { _, hint in AccessibilityNotification.Announcement(hint).post() }
    }

    // MARK: Jogadas

    private func send(_ move: PoquerRules.Move) {
        guard isMine, PoquerRules.applying(move, to: state) != nil else { return }
        _ = play(move)
    }

    private func raise() {
        if range != nil { send(.raise(to: target)) }
    }

    private func set(_ value: Int) {
        guard let range else { return }
        amount = max(range.lowerBound, min(range.upperBound, value / PoquerOptions.chip * PoquerOptions.chip))
    }

    /// Paga e aumenta mais esta fração do pote.
    private func share(_ part: Double) -> Int { state.bet + Int(part * Double(state.pot + state.cost)) }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        let step = max(PoquerOptions.chip, state.bigBlind / 2)
        switch press.key {
        case .leftArrow: set(target - step)
        case .rightArrow: set(target + step)
        case .downArrow: set(target - 10 * step)
        case .upArrow: set(target + 10 * step)
        // Segurar uma tecla só serve para mudar a aposta.
        case _ where press.phase == .repeat: return .handled
        case .return where state.isOver && !state.isMatchOver: send(.nextHand)
        case .space where !state.isOver: send(state.cost > 0 ? .call : .check)
        default:
            switch press.characters.lowercased() {
            case "d": send(.fold)
            case "p": send(state.cost > 0 ? .call : .check)
            case "a": raise()
            case "1": set(share(0.5))
            case "2": set(share(1))
            case "3": set(all)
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
            .multilineTextAlignment(.center)
            .lineLimit(state.isOver ? 3 : 1)
            .minimumScaleFactor(0.85)
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 8) {
            VStack(spacing: 8) {
                if state.isOver {
                    if !state.isMatchOver {
                        Button("Próxima mão") { send(.nextHand) }
                            .buttonStyle(.glassProminent)
                            .disabled(!canAct)
                            .help("Próxima mão (Return)")
                    }
                } else if isMine {
                    HStack(spacing: 8) {
                        if state.cost > 0 {
                            Button("Desistir") { send(.fold) }.help("Desistir da mão (D)")
                            Button(state.cost == state.players[0].chips ? "Pagar tudo, \(tally(state.cost))" : "Pagar \(tally(state.cost))") { send(.call) }
                                .help("Pagar (Espaço)")
                        } else {
                            Button("Passar") { send(.check) }.help("Passar sem apostar (Espaço)")
                        }
                        if range != nil {
                            Button(target == all ? "Pôr tudo, \(tally(target))" : state.bet == 0 ? "Apostar \(tally(target))" : "Aumentar para \(tally(target))") { raise() }
                                .buttonStyle(.glassProminent)
                                .monospacedDigit()
                                .help("\(state.bet == 0 ? "Apostar" : "Aumentar") (A)")
                        }
                    }
                    if let range, range.lowerBound < range.upperBound { sizes(range) }
                }
            }
            .buttonStyle(.glass)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    /// O sinal dentro de um texto dá a todos os botões a altura da linha: sozinho, o de menos é bem mais baixo que o de mais.
    private func sizes(_ range: ClosedRange<Int>) -> some View {
        let step = max(PoquerOptions.chip, state.bigBlind / 2)
        return HStack(spacing: 8) {
            Button { set(target - step) } label: { Text(Image(systemName: "minus")) }
                .accessibilityLabel("Menos")
                .disabled(target <= range.lowerBound)
                .help("Menos \(step) (←)")
            Button { set(target + step) } label: { Text(Image(systemName: "plus")) }
                .accessibilityLabel("Mais")
                .disabled(target >= range.upperBound)
                .help("Mais \(step) (→)")
            Button("½ pote") { set(share(0.5)) }.help("Metade do pote (1)")
            Button("Pote") { set(share(1)) }.help("O valor do pote (2)")
            if range.upperBound == all { Button("Tudo") { set(all) }.help("Todas as suas fichas (3)") }
        }
        .controlSize(.small)
    }
}
