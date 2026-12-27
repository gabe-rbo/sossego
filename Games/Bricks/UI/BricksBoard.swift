import ArcadeKit
import BricksRules
import SuiteUI
import SwiftUI

/// O campo: desenho, teclado e mouse.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`: o desenho muda
/// sempre, e o resto só quando um dos seus valores muda. Mouse, teclado e foco ficam parados.
struct BricksBoard: View {
    let session: RealtimeSession<BricksRules>

    /// A posição no momento de uma ação do jogador. O campo só existe enquanto há partida.
    private var state: BricksState { session.run!.state }

    @FocusState private var isFocused: Bool
    /// Direções seguradas no teclado agora.
    @State private var held: Set<Int> = []
    @State private var isPressing = false

    var body: some View {
        GeometryReader { proxy in
            let unit = max(1, min(proxy.size.width / BricksState.width, proxy.size.height / BricksState.height, 70))
            ZStack {
                Live(session: session) { state, _ in
                    BrickWall(bricks: state.bricks, unit: unit).equatable()
                }
                Live(session: session) { state, progress in
                    let drawing = BricksDrawing(state: state, progress: session.isRunning ? progress : 0, unit: unit)
                    Canvas { context, _ in drawing.drawPlay(&context) }
                }
            }
            .frame(width: unit * BricksState.width, height: unit * BricksState.height)
            .contentShape(.rect)
            .onContinuousHover { phase in
                if case .active(let location) = phase { session.send(.aim(location.x / unit)) }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isFocused = true
                        if session.isPaused, !isPressing { session.resume() }
                        session.send(.aim(value.location.x / unit))
                        if !isPressing { session.send(.launch) }
                        isPressing = true
                    }
                    .onEnded { _ in isPressing = false })
            .accessibilityHidden(true)
            .overlay {
                Live(session: session) { state, _ in
                    FieldLabel(
                        text: "Quebra-muro: \(state.score) pontos, \(state.lives) vidas, \(state.breakableLeft) tijolos")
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
        // Uma pausa solta as teclas; na volta o campo recebe o teclado e o que ainda está apertado.
        .onChange(of: session.isPaused) {
            if session.isPaused {
                held = []
            } else {
                sendHeld()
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
        session.send(.push(held.reduce(0, +)))
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        guard !session.status.isFinished else { return .ignored }
        let direction: Int? = switch press.key {
        case .leftArrow: -1
        case .rightArrow: 1
        default:
            switch press.characters.lowercased() {
            case "a": -1
            case "d": 1
            default: nil
            }
        }
        if let direction {
            // A repetição de quem segura a tecla não muda nada, mas não pode tocar o alerta do sistema.
            if press.phase == .repeat { return .handled }
            if press.phase == .down {
                if session.isPaused { session.resume() }
                held.insert(direction)
            } else {
                held.remove(direction)
            }
            sendHeld()
            return .handled
        }
        guard press.key == .space || press.key == .upArrow else { return .ignored }
        if press.phase == .down {
            if session.isPaused { session.resume() } else { session.send(.launch) }
        }
        return .handled
    }
}

/// A parte da tela que acompanha a partida quadro a quadro.
private struct Live<Content: View>: View {
    let session: RealtimeSession<BricksRules>
    @ViewBuilder let content: (BricksState, Double) -> Content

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
