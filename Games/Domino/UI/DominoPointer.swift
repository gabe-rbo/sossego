import AppKit
import SwiftUI

/// Clique e arrasto de uma peça da mão. Vale já no primeiro clique, mesmo com a janela em segundo plano.
struct DominoPointer: NSViewRepresentable {
    /// Quanto o ponteiro andou desde o clique, onde está (a partir do canto da peça) e se soltou.
    let handler: (CGSize, CGPoint, Bool) -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.handler = handler }

    final class Catcher: NSView {
        var handler: ((CGSize, CGPoint, Bool) -> Void)?
        private var start = CGPoint.zero

        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) { start = convert(event.locationInWindow, from: nil) }
        override func mouseDragged(with event: NSEvent) { report(event, ended: false) }
        override func mouseUp(with event: NSEvent) { report(event, ended: true) }

        private func report(_ event: NSEvent, ended: Bool) {
            let point = convert(event.locationInWindow, from: nil)
            handler?(CGSize(width: point.x - start.x, height: point.y - start.y), point, ended)
        }
    }
}
