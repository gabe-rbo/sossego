import InvasionRules
import SuiteUI
import SwiftUI

/// O campo: desenho, teclado e mouse.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`: o desenho muda
/// sempre, e o resto só quando um dos seus valores muda. Mouse, teclado e foco ficam parados.
struct InvasionBoard: View {
    private enum Key: Hashable { case left, right, fire }

    let session: RealtimeSession<InvasionRules>

    /// A posição no momento de uma ação do jogador. O campo só existe enquanto há partida.
    private var state: InvasionState { session.run!.state }

    @FocusState private var isFocused: Bool
    @State private var held: Set<Key> = []
    @State private var isPressing = false

    var body: some View {
        GeometryReader { proxy in
            let unit = max(1, min(proxy.size.width / InvasionState.width, proxy.size.height / InvasionState.height, 30))
            Live(session: session) { state, progress in
                let drawing = InvasionDrawing(state: state, progress: session.isRunning ? progress : 0, unit: unit)
                Canvas { context, _ in drawing.draw(&context) }
            }
            .frame(width: unit * InvasionState.width, height: unit * InvasionState.height)
            .contentShape(.rect)
            .onContinuousHover { phase in
                if case .active(let location) = phase { session.send(.aim(location.x / unit)) }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isFocused = true
                        if session.isPaused, !isPressing { session.resume() }
                        isPressing = true
                        session.send(.aim(value.location.x / unit))
                        session.send(.mouseFire(true))
                    }
                    .onEnded { _ in
                        isPressing = false
                        session.send(.mouseFire(false))
                    })
            .accessibilityHidden(true)
            .overlay {
                Live(session: session) { state, _ in
                    FieldLabel(text: "Cerco: \(state.score) pontos, \(state.lives) vidas, \(state.bugs.count) insetos")
                        .equatable()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat, .up], action: handle)
        .onAppear { isFocused = true }
        // Uma pausa solta tudo; na volta o campo recebe o teclado de novo.
        .onChange(of: session.isPaused) {
            if session.isPaused {
                held = []
            } else {
                sendHeld()
                if !isPressing { session.send(.mouseFire(false)) }
                Task { isFocused = true }
            }
        }
        .onChange(of: session.isPreparing) {
            if !session.isPreparing {
                held = []
                Task { isFocused = true }
            }
        }
        .onChange(of: isFocused) {
            if !isFocused {
                held = []
                sendHeld()
            }
        }
    }

    private func sendHeld() {
        session.send(.push((held.contains(.right) ? 1 : 0) - (held.contains(.left) ? 1 : 0)))
        session.send(.keyFire(held.contains(.fire)))
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        guard !session.status.isFinished else { return .ignored }
        let key: Key? = switch press.key {
        case .leftArrow: .left
        case .rightArrow: .right
        case .upArrow, .space: .fire
        default:
            switch press.characters.lowercased() {
            case "a": .left
            case "d": .right
            default: nil
            }
        }
        guard let key else { return .ignored }
        // A repetição de quem segura a tecla não muda nada, mas não pode tocar o alerta do sistema.
        if press.phase == .repeat { return .handled }
        if press.phase == .down {
            if session.isPaused { session.resume() }
            held.insert(key)
        } else {
            held.remove(key)
        }
        sendHeld()
        return .handled
    }
}

/// A parte da tela que acompanha a partida quadro a quadro.
private struct Live<Content: View>: View {
    let session: RealtimeSession<InvasionRules>
    @ViewBuilder let content: (InvasionState, Double) -> Content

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
