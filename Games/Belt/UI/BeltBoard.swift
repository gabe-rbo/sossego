import AppKit
import ArcadeKit
import BeltRules
import SuiteUI
import SwiftUI

/// O campo: desenho, teclado e mouse.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`: o desenho muda
/// sempre, e o resto só quando um dos seus valores muda. Mouse, teclado e foco ficam parados.
struct BeltBoard: View {
    private enum Key: Hashable { case left, right, thrust, fire }

    let session: RealtimeSession<BeltRules>

    /// A posição no momento de uma ação do jogador. O campo só existe enquanto há partida.
    private var state: BeltState { session.run!.state }

    @FocusState private var isFocused: Bool
    @State private var held: Set<Key> = []
    @State private var isPressing = false

    var body: some View {
        GeometryReader { proxy in
            let unit = max(1, min(proxy.size.width / BeltState.width, proxy.size.height / BeltState.height, 32))
            ZStack {
                BeltSky(unit: unit).equatable()
                Live(session: session) { state, progress in
                    let drawing = BeltDrawing(state: state, progress: session.isRunning ? progress : 0, unit: unit)
                    Canvas { context, _ in drawing.draw(&context) }
                }
                .accessibilityHidden(true)
                Live(session: session) { state, _ in
                    FieldLabel(
                        text: "Cinturão: \(state.score) pontos, \(state.lives) vidas, \(state.rocks.count) pedras")
                        .equatable()
                }
                ShipPointer(
                    onAim: { session.send(.aim(Vector($0.x / unit, $0.y / unit))) },
                    onButtons: { thrust, fire in
                        isFocused = true
                        isPressing = thrust || fire
                        if session.isPaused, isPressing { session.resume() }
                        session.send(.mouse(thrust: thrust, fire: fire))
                    })
            }
            .frame(width: unit * BeltState.width, height: unit * BeltState.height)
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
                // Um botão solto durante a pausa não chegou à partida.
                if !isPressing { session.send(.mouse(thrust: false, fire: false)) }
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
        session.send(.keys(ShipControls(
            turn: (held.contains(.right) ? 1 : 0) - (held.contains(.left) ? 1 : 0),
            thrust: held.contains(.thrust), fire: held.contains(.fire))))
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        guard !session.status.isFinished else { return .ignored }
        let letter = press.characters.lowercased()
        if press.key == .downArrow || letter == "s" {
            if press.phase == .down { session.send(.jump) }
            return .handled
        }
        let key: Key? = switch press.key {
        case .leftArrow: .left
        case .rightArrow: .right
        case .upArrow: .thrust
        case .space: .fire
        default:
            switch letter {
            case "a": .left
            case "d": .right
            case "w": .thrust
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
    let session: RealtimeSession<BeltRules>
    @ViewBuilder let content: (BeltState, Double) -> Content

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

/// O SwiftUI não entrega o botão direito segurado, por isso esta camada em AppKit.
private struct ShipPointer: NSViewRepresentable {
    let onAim: (CGPoint) -> Void
    let onButtons: (_ thrust: Bool, _ fire: Bool) -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }

    func updateNSView(_ view: Catcher, context: Context) {
        view.onAim = onAim
        view.onButtons = onButtons
    }

    final class Catcher: NSView {
        var onAim: ((CGPoint) -> Void)?
        var onButtons: ((Bool, Bool) -> Void)?
        private var thrust = false
        private var fire = false

        override var isFlipped: Bool { true }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
        }

        private func aim(_ event: NSEvent) { onAim?(convert(event.locationInWindow, from: nil)) }

        private func set(thrust: Bool? = nil, fire: Bool? = nil, _ event: NSEvent) {
            self.thrust = thrust ?? self.thrust
            self.fire = fire ?? self.fire
            aim(event)
            onButtons?(self.thrust, self.fire)
        }

        override func mouseMoved(with event: NSEvent) { aim(event) }
        override func mouseDragged(with event: NSEvent) { aim(event) }
        override func rightMouseDragged(with event: NSEvent) { aim(event) }
        override func mouseDown(with event: NSEvent) { set(fire: true, event) }
        override func mouseUp(with event: NSEvent) { set(fire: false, event) }
        override func rightMouseDown(with event: NSEvent) { set(thrust: true, event) }
        override func rightMouseUp(with event: NSEvent) { set(thrust: false, event) }
        override func menu(for event: NSEvent) -> NSMenu? { nil }
    }
}
