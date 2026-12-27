import AppKit
import SwiftUI

/// Eventos do mouse que o SwiftUI não entrega: botão direito, botão do meio, rolagem e pinça.
struct PointerCatcher: NSViewRepresentable {
    enum Event {
        /// `starts` diz que o botão acabou de descer.
        case erase(CGPoint, starts: Bool), endErase
        case pan(CGSize)
        case zoom(CGFloat, CGPoint)
    }

    let handle: (Event) -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.handle = handle }

    final class Catcher: NSView {
        var handle: ((Event) -> Void)?
        override var isFlipped: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? {
            switch NSApp.currentEvent?.type {
            case .rightMouseDown, .otherMouseDown, .scrollWheel, .magnify: super.hitTest(point)
            default: nil
            }
        }

        private func place(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

        override func rightMouseDown(with event: NSEvent) { handle?(.erase(place(event), starts: true)) }
        override func rightMouseDragged(with event: NSEvent) { handle?(.erase(place(event), starts: false)) }
        override func rightMouseUp(with event: NSEvent) { handle?(.endErase) }
        override func otherMouseDown(with event: NSEvent) {}
        override func otherMouseDragged(with event: NSEvent) { handle?(.pan(CGSize(width: event.deltaX, height: event.deltaY))) }
        override func magnify(with event: NSEvent) { handle?(.zoom(1 + event.magnification, place(event))) }

        override func scrollWheel(with event: NSEvent) {
            // Dois dedos passeiam; a roda de um mouse, ou ⌘ com qualquer um, aproxima.
            if event.hasPreciseScrollingDeltas, !event.modifierFlags.contains(.command) {
                handle?(.pan(CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY)))
            } else if event.scrollingDeltaY != 0 {
                let step = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY * 0.01 : (event.scrollingDeltaY > 0 ? 0.12 : -0.12)
                handle?(.zoom(exp(step), place(event)))
            }
        }
    }
}
