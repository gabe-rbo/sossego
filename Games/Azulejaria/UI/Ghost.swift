import AzulejariaRules
import SuiteUI
import SwiftUI

/// O que está prestes a mudar: a obra sob o ponteiro, as casas a apagar e o cursor.
struct GhostView: View, Equatable {
    var placements: [Placement] = []
    var erased: [Int] = []
    /// Casa em que a obra não vale.
    var culprit: Int?
    var cursor: Int?
    let layout: Layout
    let camera: Camera

    var body: some View {
        Canvas { context, _ in
            for cell in erased {
                let box = Path(roundedRect: camera.rect(cell).insetBy(dx: 1, dy: 1), cornerRadius: camera.cell * 0.15)
                context.fill(box, with: .color(Palette.warning.opacity(0.3)))
                context.stroke(box, with: .color(Palette.warning), lineWidth: 1.5)
            }
            if !placements.isEmpty {
                let after = layout.applying(placements)
                context.drawLayer { layer in
                    layer.opacity = 0.72
                    for placement in placements { draw(placement, after, layer) }
                }
                for placement in placements {
                    context.stroke(Path(roundedRect: camera.rect(placement.cell), cornerRadius: camera.cell * 0.12),
                                   with: .color(Theme.selection.opacity(0.8)), lineWidth: 1.2)
                }
            }
            if let culprit {
                let rect = camera.rect(culprit)
                context.stroke(Path(roundedRect: rect, cornerRadius: camera.cell * 0.15), with: .color(Palette.warning), lineWidth: 3)
                var cross = Path()
                let inner = rect.insetBy(dx: rect.width * 0.25, dy: rect.width * 0.25)
                cross.move(to: inner.origin)
                cross.addLine(to: CGPoint(x: inner.maxX, y: inner.maxY))
                cross.move(to: CGPoint(x: inner.maxX, y: inner.minY))
                cross.addLine(to: CGPoint(x: inner.minX, y: inner.maxY))
                context.stroke(cross, with: .color(Palette.warning), style: .init(lineWidth: 3, lineCap: .round))
            }
            if let cursor {
                context.stroke(Path(roundedRect: camera.rect(cursor).insetBy(dx: -1, dy: -1), cornerRadius: camera.cell * 0.18),
                               with: .color(Theme.selection), lineWidth: 3)
            }
        }
        .allowsHitTesting(false)
    }

    private func draw(_ placement: Placement, _ after: Layout, _ context: GraphicsContext) {
        let rect = camera.rect(placement.cell)
        switch placement.machine {
        case .empty: break
        case .belt: BeltArt.draw(sides: BeltArt.sources(placement.cell, after), facing: placement.facing, in: rect, context)
        default:
            if placement.machine == .tunnelIn || placement.machine == .tunnelOut {
                BeltArt.draw(sides: [2], facing: placement.facing, in: rect, context)
            }
            MachineArt.draw(placement.machine, facing: placement.facing, deposit: Deposit(code: layout.ground[placement.cell]), in: rect, context)
        }
    }
}

/// Eventos do mouse que o SwiftUI não entrega: botão direito, botão do meio, rolagem e pinça.
struct PointerCatcher: NSViewRepresentable {
    enum Event {
        case erase(CGPoint), endErase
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

        override func rightMouseDown(with event: NSEvent) { handle?(.erase(place(event))) }
        override func rightMouseDragged(with event: NSEvent) { handle?(.erase(place(event))) }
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
