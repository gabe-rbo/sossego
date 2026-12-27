import AppKit
import SwiftUI

/// Mouse sobre o balcão inteiro: apertar, arrastar, soltar e passar por cima.
struct EmporioPointer: NSViewRepresentable {
    enum Event { case down(CGPoint), dragged(CGPoint), up(CGPoint), moved(CGPoint), exited }

    let handler: (Event) -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) {
        view.handler = context.environment.isEnabled ? handler : nil
    }

    final class CatcherView: NSView {
        var handler: ((Event) -> Void)?

        override var isFlipped: Bool { true }
        private func place(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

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
    }
}
