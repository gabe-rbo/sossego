import AppKit
import SwiftUI

extension View {
    /// Dois dedos para o lado no trackpad: `1` para a página seguinte, `-1` para a anterior.
    func passesPages(_ turn: @escaping (Int) -> Void) -> some View { background { SwipeReader(turn: turn) } }
}

private struct SwipeReader: NSViewRepresentable {
    let turn: (Int) -> Void

    func makeNSView(context: Context) -> Reader { Reader() }
    func updateNSView(_ view: Reader, context: Context) { view.turn = turn }

    final class Reader: NSView {
        var turn: ((Int) -> Void)?
        private var monitor: Any?
        private var travelled: CGFloat = 0
        /// Um gesto passa uma página só, por mais longo que seja.
        private var isSpent = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                MainActor.assumeIsolated { self?.read(event) }
                return event
            }
        }

        private func read(_ event: NSEvent) {
            guard event.window === window, event.momentumPhase.isEmpty else { return }
            if event.phase.contains(.began) { (travelled, isSpent) = (0, false) }
            guard !isSpent, abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return }
            travelled += event.scrollingDeltaX
            guard abs(travelled) > 45 else { return }
            isSpent = true
            turn?(travelled < 0 ? 1 : -1)
        }
    }
}
