import AppKit
import SwiftUI

/// Mouse sobre uma região: apertar, arrastar, soltar, passar por cima e girar a roda. As posições saem nas
/// coordenadas da tela inteira do jogo, para uma peça poder ir da mão ao jardim em um arrasto só.
struct CanteiroPointer: NSViewRepresentable {
    enum Event {
        case down(CGPoint), dragged(CGPoint), up(CGPoint), moved(CGPoint), exited
        /// Um passo da roda.
        case turn
    }

    /// O canto desta região na tela do jogo.
    let origin: CGPoint
    let handler: (Event) -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) {
        view.origin = origin
        view.handler = context.environment.isEnabled ? handler : nil
    }

    final class CatcherView: NSView {
        var origin = CGPoint.zero
        var handler: ((Event) -> Void)?
        private var wheel: CGFloat = 0

        override var isFlipped: Bool { true }

        private func place(_ event: NSEvent) -> CGPoint {
            let local = convert(event.locationInWindow, from: nil)
            return CGPoint(x: local.x + origin.x, y: local.y + origin.y)
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                owner: self))
        }

        override func mouseDown(with event: NSEvent) { handler?(.down(place(event))) }
        override func mouseDragged(with event: NSEvent) { handler?(.dragged(place(event))) }
        override func mouseUp(with event: NSEvent) { handler?(.up(place(event))) }
        override func mouseMoved(with event: NSEvent) { handler?(.moved(place(event))) }
        override func mouseExited(with event: NSEvent) { handler?(.exited) }

        override func scrollWheel(with event: NSEvent) {
            // A inércia do trackpad faria a peça rodopiar.
            guard event.momentumPhase.isEmpty else { return }
            if event.phase == .began { wheel = 0 }
            if !event.hasPreciseScrollingDeltas {
                if event.scrollingDeltaY != 0 { handler?(.turn) }
                return
            }
            wheel += event.scrollingDeltaY
            if abs(wheel) >= 30 {
                wheel = 0
                handler?(.turn)
            }
        }
    }
}
