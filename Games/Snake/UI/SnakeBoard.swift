import SnakeRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O campo: desenho, teclado e mouse.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`: o desenho muda
/// sempre, e o resto só quando um dos seus valores muda. Mouse, teclado e foco ficam parados.
struct SnakeBoard: View {
    let session: RealtimeSession<SnakeRules>

    /// A posição no momento de uma ação do jogador. O campo só existe enquanto há partida.
    private var state: SnakeState { session.run!.state }

    @FocusState private var isFocused: Bool
    @State private var isPressing = false

    var body: some View {
        GeometryReader { proxy in
            let size = session.options.field.size
            let cell = max(1, min(proxy.size.width / CGFloat(size.columns), proxy.size.height / CGFloat(size.rows), 44)
                .rounded(.down))
            ZStack {
                SnakeField(size: size, wraps: session.options.wraps, cell: cell).equatable()
                Live(session: session) { state, progress in
                    Canvas { context, _ in
                        SnakeDrawing(state: state, progress: progress, cell: cell).draw(&context)
                    }
                }
            }
            .frame(width: cell * CGFloat(size.columns), height: cell * CGFloat(size.rows))
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        // Uma curva por clique, mesmo que o ponteiro se mexa.
                        guard !isPressing else { return }
                        isPressing = true
                        isFocused = true
                        let target = GridPoint(Int(value.location.y / cell), Int(value.location.x / cell))
                        // Antes da largada, qualquer clique começa.
                        if let turn = state.turn(toward: target) ?? (state.isWaiting ? state.heading : nil) {
                            steer(turn)
                        }
                    }
                    .onEnded { _ in isPressing = false })
            .accessibilityHidden(true)
            .overlay {
                Live(session: session) { state, _ in
                    FieldLabel(text: "Campo da cobrinha, \(state.score) pontos").equatable()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        // Dez segundos sem largar: pausa, para não gastar energia redesenhando um campo parado.
        .background {
            Live(session: session) { state, _ in
                Color.clear.onChange(of: state.isWaiting && state.waited >= 600) { _, isIdle in
                    if isIdle { session.pause() }
                }
            }
        }
        // Voltar de uma pausa ou começar outra partida devolve o teclado ao campo.
        .onChange(of: session.isRunning) {
            if session.isRunning { Task { isFocused = true } }
        }
    }

    private func steer(_ direction: GridDirection) {
        if session.isPaused { session.resume() }
        session.send(.turn(direction))
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        if press.key == .space {
            if press.phase == .down, !session.status.isFinished {
                session.isPaused ? session.resume() : session.pause()
            }
            return .handled
        }
        let direction: GridDirection? = switch press.key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        case .rightArrow: .right
        default:
            switch press.characters.lowercased() {
            case "w": .up
            case "s": .down
            case "a": .left
            case "d": .right
            default: nil
            }
        }
        guard let direction, !session.status.isFinished else { return .ignored }
        if press.phase == .down { steer(direction) }
        return .handled
    }
}

/// A parte da tela que acompanha a partida quadro a quadro.
private struct Live<Content: View>: View {
    let session: RealtimeSession<SnakeRules>
    @ViewBuilder let content: (SnakeState, Double) -> Content

    var body: some View {
        if let run = session.run { content(run.state, run.progress) }
    }
}

/// O campo para leitores de tela, refeito só quando o texto muda.
private struct FieldLabel: View, Equatable {
    let text: String

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(text)
    }
}
