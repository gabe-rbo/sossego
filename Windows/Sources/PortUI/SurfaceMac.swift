#if os(macOS)
import AppKit
import AppKitBackend
import CoreText
import PortDraw
import SwiftCrossUI

// Só para desenvolver: quem usa Mac tem a versão feita com SwiftUI. Assim as telas se conferem aqui antes do Windows.

struct Surface: NSViewRepresentable {
    let content: SurfaceContent

    func makeNSView(context: Context) -> SurfaceNSView {
        DrawingSystem.measurer = CoreTextMeasurer()
        return SurfaceNSView()
    }

    func updateNSView(_ view: SurfaceNSView, context: Context) {
        view.environment = context.environment
        let wantsFocus = content.focusRequest != view.content.focusRequest
        view.content = content
        view.needsDisplay = true
        if wantsFocus { DispatchQueue.main.async { view.window?.makeFirstResponder(view) } }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SurfaceNSView, context: Context) -> ViewSize {
        ViewSize(proposal.width ?? 10, proposal.height ?? 10)
    }
}

final class SurfaceNSView: NSView {
    var content = SurfaceContent()
    var environment: EnvironmentValues?
    private var gesture: SurfacePointer.Button?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { content.key != nil }

    override func draw(_ dirty: NSRect) {
        guard let draw = content.draw, let environment, let context = NSGraphicsContext.current?.cgContext else { return }
        QuartzRenderer(context: context).draw(draw(bounds.size, environment))
    }

    /// Quem só desenha deixa o mouse passar para o que está atrás.
    override func hitTest(_ point: NSPoint) -> NSView? { content.pointer == nil ? nil : super.hitTest(point) }

    // MARK: Mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    private func send(_ phase: SurfacePointer.Phase, _ event: NSEvent) {
        var pointer = SurfacePointer(
            phase: phase, button: gesture ?? .primary, location: convert(event.locationInWindow, from: nil),
            modifiers: EventModifiers(event.modifierFlags))
        if phase == .scrolled { pointer.scroll = CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY) }
        if phase == .began { pointer.clicks = event.clickCount }
        content.pointer?(pointer)
    }
    private func press(_ button: SurfacePointer.Button, _ event: NSEvent) {
        guard gesture == nil else { return }
        gesture = button
        if content.key != nil { window?.makeFirstResponder(self) }
        send(.began, event)
    }
    private func release(_ event: NSEvent) {
        send(.ended, event)
        gesture = nil
    }

    override func mouseDown(with event: NSEvent) { press(event.modifierFlags.contains(.control) ? .secondary : .primary, event) }
    override func mouseDragged(with event: NSEvent) { send(.moved, event) }
    override func mouseUp(with event: NSEvent) { release(event) }
    override func rightMouseDown(with event: NSEvent) { press(.secondary, event) }
    override func rightMouseDragged(with event: NSEvent) { send(.moved, event) }
    override func rightMouseUp(with event: NSEvent) { release(event) }
    override func mouseMoved(with event: NSEvent) { send(.hovered, event) }
    override func mouseExited(with event: NSEvent) { send(.left, event) }
    override func scrollWheel(with event: NSEvent) { send(.scrolled, event) }

    // MARK: Teclado

    private func key(_ event: NSEvent, _ phase: KeyPress.Phases) -> Bool {
        guard let character = event.charactersIgnoringModifiers?.first else { return false }
        return content.key?(KeyPress(
            key: KeyEquivalent(character), characters: event.characters ?? "", modifiers: EventModifiers(event.modifierFlags),
            phase: phase)) ?? false
    }
    override func keyDown(with event: NSEvent) { if !key(event, event.isARepeat ? .repeat : .down) { super.keyDown(with: event) } }
    override func keyUp(with event: NSEvent) { if !key(event, .up) { super.keyUp(with: event) } }
    override func becomeFirstResponder() -> Bool {
        content.focusChanged?(true)
        return true
    }
    override func resignFirstResponder() -> Bool {
        content.focusChanged?(false)
        return true
    }
}

extension EventModifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.command) { insert(.command) }
    }
}

// MARK: Desenho

private func font(for run: TextRun) -> NSFont {
    let weight: NSFont.Weight = switch run.weight {
    case ..<350: .light
    case ..<450: .regular
    case ..<550: .medium
    case ..<650: .semibold
    case ..<750: .bold
    default: .heavy
    }
    let design: NSFontDescriptor.SystemDesign = switch run.design {
    case .standard: .default
    case .serif: .serif
    case .rounded: .rounded
    case .monospaced: .monospaced
    }
    var descriptor = NSFont.systemFont(ofSize: run.size, weight: weight).fontDescriptor
    descriptor = descriptor.withDesign(design) ?? descriptor
    if run.isItalic { descriptor = descriptor.withSymbolicTraits(.italic) }
    return NSFont(descriptor: descriptor, size: run.size) ?? .systemFont(ofSize: run.size)
}

private func attributed(_ run: TextRun, _ color: NSColor = .black) -> NSAttributedString {
    NSAttributedString(string: run.string, attributes: [.font: font(for: run), .foregroundColor: color])
}

struct CoreTextMeasurer: TextMeasurer {
    func size(of run: TextRun, width: CGFloat) -> CGSize {
        if run.isSymbol { return Symbols.size(of: run) }
        let setter = CTFramesetterCreateWithAttributedString(attributed(run))
        let size = CTFramesetterSuggestFrameSizeWithConstraints(
            setter, CFRange(), nil, CGSize(width: width.isFinite ? width : 100_000, height: 100_000), nil)
        return CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
    }
}

private struct QuartzRenderer {
    let context: CGContext

    func draw(_ commands: [DrawCommand]) {
        for command in commands {
            context.saveGState()
            for clip in command.state.clips {
                context.addPath(cgPath(clip.path.applying(clip.transform)))
                context.clip(using: clip.isEvenOdd ? .evenOdd : .winding)
            }
            context.concatenate(command.state.transform)
            context.setAlpha(command.state.opacity)
            switch command.state.blendMode {
            case .normal: break
            case .destinationIn: context.setBlendMode(.destinationIn)
            case .destinationOut: context.setBlendMode(.destinationOut)
            }
            draw(command.kind, brightness: command.state.brightness)
            context.restoreGState()
        }
    }

    private func draw(_ kind: DrawCommand.Kind, brightness: CGFloat) {
        switch kind {
        case .fill(let path, let paint, let isEvenOdd):
            fill(cgPath(path), paint, isEvenOdd ? .evenOdd : .winding, brightness)
        case .stroke(let path, let paint, let style):
            fill(outline(cgPath(path), style), paint, .winding, brightness)
        case .text(let run, let paint, let box):
            if run.isSymbol { return draw(Symbols.commands(for: run, paint: paint, in: box)) }
            guard case .solid(let color) = paint else { return }
            let setter = CTFramesetterCreateWithAttributedString(attributed(run, NSColor(cgColor: cg(color, brightness))!))
            // O CoreText conta de baixo para cima.
            context.translateBy(x: box.minX, y: box.minY)
            context.scaleBy(x: 1, y: -1)
            context.textMatrix = .identity
            let size = CGSize(width: box.width + 1, height: max(box.height, run.size * 1.3) + 1)
            let frame = CTFramesetterCreateFrame(
                setter, CFRange(), CGPath(rect: CGRect(x: 0, y: -size.height, width: size.width, height: size.height), transform: nil), nil)
            CTFrameDraw(frame, context)
        case .layer(let commands):
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            context.setAlpha(1)
            draw(commands)
            context.endTransparencyLayer()
        }
    }

    private func fill(_ path: CGPath, _ paint: Paint, _ rule: CGPathFillRule, _ brightness: CGFloat) {
        context.addPath(path)
        switch paint {
        case .solid(let color):
            context.setFillColor(cg(color, brightness))
            context.fillPath(using: rule)
        case .linear(let stops, let from, let to):
            context.clip(using: rule)
            context.drawLinearGradient(gradient(stops, brightness), start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        case .radial(let stops, let center, let start, let end):
            context.clip(using: rule)
            context.drawRadialGradient(gradient(stops, brightness), startCenter: center, startRadius: start, endCenter: center, endRadius: end,
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    private func cg(_ color: RGBA, _ brightness: CGFloat) -> CGColor {
        func lift(_ value: Float) -> CGFloat { min(1, CGFloat(value) + brightness) }
        return CGColor(srgbRed: lift(color.red), green: lift(color.green), blue: lift(color.blue), alpha: CGFloat(color.alpha))
    }

    private func gradient(_ stops: [PaintStop], _ brightness: CGFloat) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { cg($0.color, brightness) } as CFArray,
                   locations: stops.map(\.location))!
    }

    private func outline(_ path: CGPath, _ style: StrokeStyle) -> CGPath {
        let dashed = style.dash.isEmpty ? path : path.copy(dashingWithPhase: style.dashPhase, lengths: style.dash)
        return dashed.copy(strokingWithWidth: style.lineWidth, lineCap: style.lineCap, lineJoin: style.lineJoin, miterLimit: style.miterLimit)
    }

    private func cgPath(_ path: Path) -> CGPath {
        let result = CGMutablePath()
        for element in path.elements {
            switch element {
            case .move(let p): result.move(to: p)
            case .line(let p): result.addLine(to: p)
            case .quadCurve(let p, let c): result.addQuadCurve(to: p, control: c)
            case .curve(let p, let c, let d): result.addCurve(to: p, control1: c, control2: d)
            case .closeSubpath: result.closeSubpath()
            }
        }
        for item in path.derived {
            switch item {
            case .stroked(let path, let style): result.addPath(outline(cgPath(path), style))
            case .union(let a, let b): result.addPath(cgPath(a).union(cgPath(b)))
            }
        }
        return result
    }
}
#endif
