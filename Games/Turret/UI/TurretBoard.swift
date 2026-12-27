import AppKit
import SuiteUI
import SwiftUI
import TurretRules

/// O campo: desenho, teclado e mouse.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`, e cada camada só
/// é redesenhada quando o que ela mostra muda.
struct TurretBoard: View {
    let session: RealtimeSession<TurretRules>

    @FocusState private var isFocused: Bool
    /// Lados segurados no teclado, na ordem em que foram apertados.
    @State private var held: [Int] = []
    @State private var isLowering = false

    var body: some View {
        GeometryReader { proxy in
            let width = session.options.width.columns
            let unit = max(8, floor(min(proxy.size.width / CGFloat(width + 2),
                                        proxy.size.height / (CGFloat(TurretState.height) + 0.4))))
            let size = TurretDrawing(width: width, unit: unit).size
            ZStack {
                TurretSky(width: width, unit: unit).equatable()
                Live(session) { state, _ in
                    TurretPile(pile: state.cells, width: state.width, unit: unit).equatable()
                }
                Live(session) { state, _ in
                    TurretFalling(stone: state.stone, number: state.count, pile: state.cells,
                                  width: state.width, unit: unit).equatable()
                }
            }
            .frame(width: size.width, height: size.height)
            .contentShape(.rect)
            .onContinuousHover { phase in
                if case .active(let location) = phase { session.send(.aim(column(location.x, unit, width))) }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        isFocused = true
                        if session.isPaused {
                            session.resume()
                        } else if value.translation.height > unit * 1.5 {
                            session.send(.drop)
                        } else {
                            session.send(.aim(column(value.location.x, unit, width)))
                            session.send(.rotate(clockwise: true))
                        }
                    })
            .overlay { RightClick { session.send(.drop) } }
            .accessibilityHidden(true)
            .overlay {
                Live(session) { state, _ in
                    FieldLabel(text: "Torreão: \(quantity(state.courses, "fiada", "fiadas")), \(quantity(state.score, "ponto", "pontos"))").equatable()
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
                isLowering = false
            } else {
                sendHeld()
                Task { isFocused = true }
            }
        }
        .onChange(of: session.isPreparing) {
            if !session.isPreparing {
                held = []
                isLowering = false
                Task { isFocused = true }
            }
        }
        .onChange(of: isFocused) {
            if !isFocused {
                held = []
                isLowering = false
                sendHeld()
            }
        }
    }

    private func column(_ x: CGFloat, _ unit: CGFloat, _ width: Int) -> Int {
        (Int((x / unit).rounded(.down)) - 1 + width) % width
    }

    private func sendHeld() {
        session.send(.hold(held.last ?? 0))
        session.send(.lower(isLowering))
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        guard !session.status.isFinished else { return .ignored }
        let letter = press.characters.lowercased()
        let side: Int? = press.key == .leftArrow || letter == "a" ? -1
            : press.key == .rightArrow || letter == "d" ? 1 : nil
        let lowers = press.key == .downArrow || letter == "s"
        let turn: Bool? = press.key == .upArrow || letter == "w" || letter == "x" ? true
            : letter == "z" ? false : nil
        guard side != nil || lowers || turn != nil || press.key == .space else { return .ignored }
        // A repetição é contada pelas regras; a do sistema só não pode tocar o alerta.
        if press.phase == .repeat { return .handled }
        let isDown = press.phase == .down
        if isDown, session.isPaused {
            session.resume()
            // O espaço que tira da pausa não assenta a pedra.
            if press.key == .space { return .handled }
        }
        if let side {
            held.removeAll { $0 == side }
            if isDown { held.append(side) }
            sendHeld()
        } else if lowers {
            isLowering = isDown
            sendHeld()
        } else if let turn, isDown {
            session.send(.rotate(clockwise: turn))
        } else if press.key == .space, isDown {
            session.send(.drop)
        }
        return .handled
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

/// Recebe só o botão direito (ou o clique com dois dedos); o resto passa para a view de baixo.
private struct RightClick: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.action = action }

    final class Catcher: NSView {
        var action: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .rightMouseDown ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { action?() }
        override func menu(for event: NSEvent) -> NSMenu? { nil }
    }
}
