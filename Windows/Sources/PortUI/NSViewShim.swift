import Foundation
import SwiftCrossUI

// Alguns tabuleiros recebem o mouse em uma pequena `NSView`. Estas classes têm os mesmos nomes e ligam os mesmos
// métodos à nossa superfície, para que esse código sirva sem mudança.

public final class NSEvent {
    public enum EventType: Sendable {
        case leftMouseDown, leftMouseDragged, leftMouseUp, rightMouseDown, rightMouseDragged, rightMouseUp
        case mouseMoved, mouseExited, scrollWheel, otherMouseDown, magnify
    }

    public struct ModifierFlags: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let shift = Self(rawValue: EventModifiers.shift.rawValue)
        public static let control = Self(rawValue: EventModifiers.control.rawValue)
        public static let option = Self(rawValue: EventModifiers.option.rawValue)
        public static let command = Self(rawValue: EventModifiers.command.rawValue)
    }

    public struct Phase: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let began = Self(rawValue: 1)
        public static let changed = Self(rawValue: 2)
        public static let ended = Self(rawValue: 4)
    }

    public let type: EventType
    /// Já a partir do canto de cima da view.
    public let locationInWindow: CGPoint
    public let modifierFlags: ModifierFlags
    public let clickCount: Int
    public let scrollingDeltaX: CGFloat
    public let scrollingDeltaY: CGFloat
    public let deltaX: CGFloat = 0
    public let deltaY: CGFloat = 0
    public let magnification: CGFloat = 0
    /// Uma roda de mouse gira em degraus.
    public let hasPreciseScrollingDeltas = false
    public let isDirectionInvertedFromDevice = false
    public let phase: Phase = []
    public let momentumPhase: Phase = []

    init(_ type: EventType, _ pointer: SurfacePointer) {
        self.type = type
        locationInWindow = pointer.location
        modifierFlags = ModifierFlags(rawValue: pointer.modifiers.rawValue)
        clickCount = pointer.clicks
        // Em degraus, o AppKit conta linhas e não pontos.
        scrollingDeltaX = pointer.scroll.width / 10
        scrollingDeltaY = pointer.scroll.height / 10
    }
}

extension NSEvent {
    public struct EventTypeMask: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let scrollWheel = Self(rawValue: 1)
    }
    /// Serve só ao arrasto de dois dedos do trackpad do Mac; aqui, uma roda de mouse não faz jogadas.
    public static func addLocalMonitorForEvents(matching mask: EventTypeMask, handler: @escaping (NSEvent) -> NSEvent?) -> Any? { nil }
    public static func removeMonitor(_ monitor: Any) {}
}

@MainActor open class NSView {
    public init() {}
    open var isFlipped: Bool { true }
    public internal(set) var bounds = CGRect.zero
    public var trackingAreas: [NSTrackingArea] = []

    open func mouseDown(with event: NSEvent) {}
    open func mouseDragged(with event: NSEvent) {}
    open func mouseUp(with event: NSEvent) {}
    open func rightMouseDown(with event: NSEvent) {}
    open func rightMouseDragged(with event: NSEvent) {}
    open func rightMouseUp(with event: NSEvent) {}
    open func otherMouseDown(with event: NSEvent) {}
    open func otherMouseDragged(with event: NSEvent) {}
    open func otherMouseUp(with event: NSEvent) {}
    open func mouseMoved(with event: NSEvent) {}
    open func mouseExited(with event: NSEvent) {}
    open func scrollWheel(with event: NSEvent) {}
    open func magnify(with event: NSEvent) {}
    open func menu(for event: NSEvent) -> NSMenu? { nil }
    open func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    open func hitTest(_ point: CGPoint) -> NSView? { self }
    open func updateTrackingAreas() {}
    public func addTrackingArea(_ area: NSTrackingArea) {}
    public func removeTrackingArea(_ area: NSTrackingArea) {}
    public func convert(_ point: CGPoint, from view: NSView?) -> CGPoint { point }

    /// Algumas views só querem o clique direito, e dizem isso ao recusar o esquerdo.
    var isPassThrough: Bool {
        NSApp.currentEvent = NSEvent(.leftMouseDown, SurfacePointer(phase: .began, button: .primary, location: .zero, modifiers: []))
        defer { NSApp.currentEvent = nil }
        return hitTest(.zero) == nil
    }

    /// Entrega um gesto ao método certo. Devolve se a view o aceitou.
    func receive(_ pointer: SurfacePointer) -> Bool {
        let isRight = pointer.button == .secondary
        let type: NSEvent.EventType = switch pointer.phase {
        case .began: isRight ? .rightMouseDown : .leftMouseDown
        case .moved: isRight ? .rightMouseDragged : .leftMouseDragged
        case .ended: isRight ? .rightMouseUp : .leftMouseUp
        case .hovered: .mouseMoved
        case .left: .mouseExited
        case .scrolled: .scrollWheel
        }
        let event = NSEvent(type, pointer)
        NSApp.currentEvent = event
        defer { NSApp.currentEvent = nil }
        // Só o começo de um gesto pergunta quem o quer.
        if [.leftMouseDown, .rightMouseDown, .scrollWheel].contains(type), hitTest(pointer.location) == nil { return false }
        switch type {
        case .leftMouseDown: mouseDown(with: event)
        case .leftMouseDragged: mouseDragged(with: event)
        case .leftMouseUp: mouseUp(with: event)
        case .rightMouseDown: rightMouseDown(with: event)
        case .rightMouseDragged: rightMouseDragged(with: event)
        case .rightMouseUp: rightMouseUp(with: event)
        case .mouseMoved: mouseMoved(with: event)
        case .mouseExited: mouseExited(with: event)
        case .scrollWheel: scrollWheel(with: event)
        case .otherMouseDown, .magnify: break
        }
        return true
    }
}

public struct NSTrackingArea {
    public struct Options: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let mouseMoved = Self(rawValue: 1)
        public static let mouseEnteredAndExited = Self(rawValue: 2)
        public static let activeInKeyWindow = Self(rawValue: 4)
        public static let inVisibleRect = Self(rawValue: 8)
    }
    public init(rect: CGRect, options: Options, owner: Any?, userInfo: [AnyHashable: Any]? = nil) {}
}

@MainActor public struct PortViewContext { public let environment: EnvironmentValues }

@MainActor public protocol PortViewRepresentable: View {
    associatedtype NSViewType: NSView
    typealias Context = PortViewContext
    func makeNSView(context: Context) -> NSViewType
    func updateNSView(_ view: NSViewType, context: Context)
}

extension PortViewRepresentable {
    // Sem o construtor, o SwiftCrossUI leria o corpo do host antes de ele ter o ambiente.
    @ViewBuilder public var body: some View { NSViewHost(representable: self) }
}

private struct NSViewHost<R: PortViewRepresentable>: View {
    let representable: R
    @State private var holder = Holder()
    @Environment(\.self) private var environment

    final class Holder: SwiftCrossUI.ObservableObject { var view: R.NSViewType? }

    var body: some View {
        let context = PortViewContext(environment: environment)
        let view = holder.view ?? representable.makeNSView(context: context)
        let _ = holder.view = view
        let _ = representable.updateNSView(view, context: context)
        GeometryReader { proxy in
            let _ = view.bounds = CGRect(origin: .zero, size: proxy.size)
            Surface(content: SurfaceContent(pointer: { view.receive($0) }, isPassThrough: view.isPassThrough))
        }
    }
}
