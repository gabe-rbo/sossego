import Foundation
import SwiftCrossUI

// MARK: Gestos

public struct Transaction: Sendable {}
public enum CoordinateSpace: Sendable { case local, global }

/// O que um gesto lembra entre um movimento e outro.
@MainActor public final class GestureMemory {
    var start: SurfacePointer?
    var hasBegun = false
    /// Devolvem os `GestureState` ao valor de repouso.
    var resets: [() -> Void] = []
}

@MainActor public protocol Gesture<Value> {
    associatedtype Value
    /// Lê um movimento. `true` se ele é deste gesto.
    func receive(_ pointer: SurfacePointer, _ memory: GestureMemory, changed: (Value) -> Void, ended: (Value) -> Void) -> Bool
}

extension Gesture {
    public func onChanged(_ action: @escaping (Value) -> Void) -> some Gesture<Value> { ActingGesture(base: self, changed: { value, _ in action(value) }) }
    public func onEnded(_ action: @escaping (Value) -> Void) -> some Gesture<Value> { ActingGesture(base: self, ended: action) }

    public func updating<S>(
        _ state: GestureState<S>, body: @escaping (Value, inout S, inout Transaction) -> Void
    ) -> some Gesture<Value> {
        ActingGesture(base: self, changed: { value, memory in
            var transaction = Transaction()
            var next = state.wrappedValue
            body(value, &next, &transaction)
            state.set(next)
            memory.resets.append { state.reset() }
        })
    }
}

private struct ActingGesture<Base: Gesture>: Gesture {
    let base: Base
    var changed: ((Base.Value, GestureMemory) -> Void)?
    var ended: ((Base.Value) -> Void)?

    func receive(
        _ pointer: SurfacePointer, _ memory: GestureMemory, changed: (Base.Value) -> Void, ended: (Base.Value) -> Void
    ) -> Bool {
        base.receive(pointer, memory) { value in
            self.changed?(value, memory)
            changed(value)
        } ended: { value in
            self.ended?(value)
            ended(value)
        }
    }
}

public struct DragGesture: Gesture {
    public struct Value: Equatable, Sendable {
        public var startLocation: CGPoint
        public var location: CGPoint
        public var time = Date()
        public var translation: CGSize { CGSize(width: location.x - startLocation.x, height: location.y - startLocation.y) }
    }

    private let minimumDistance: CGFloat
    public init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpace = .local) { self.minimumDistance = minimumDistance }

    public func receive(_ pointer: SurfacePointer, _ memory: GestureMemory, changed: (Value) -> Void, ended: (Value) -> Void) -> Bool {
        guard let start = memory.start else { return false }
        let value = Value(startLocation: start.location, location: pointer.location)
        if !memory.hasBegun { memory.hasBegun = hypot(value.translation.width, value.translation.height) >= minimumDistance }
        guard memory.hasBegun else { return pointer.phase == .began }
        if pointer.phase == .ended { ended(value) } else { changed(value) }
        return true
    }
}

public struct SpatialTapGesture: Gesture {
    public struct Value: Equatable, Sendable { public var location: CGPoint }
    private let count: Int
    public init(count: Int = 1, coordinateSpace: CoordinateSpace = .local) { self.count = count }

    public func receive(_ pointer: SurfacePointer, _ memory: GestureMemory, changed: (Value) -> Void, ended: (Value) -> Void) -> Bool {
        guard let start = memory.start else { return false }
        if pointer.phase == .ended, start.clicks % count == 0,
            hypot(pointer.location.x - start.location.x, pointer.location.y - start.location.y) < 10 {
            ended(Value(location: pointer.location))
        }
        return true
    }
}

public struct TapGesture: Gesture {
    private let count: Int
    public init(count: Int = 1) { self.count = count }

    public func receive(_ pointer: SurfacePointer, _ memory: GestureMemory, changed: (Void) -> Void, ended: (Void) -> Void) -> Bool {
        SpatialTapGesture(count: count).receive(pointer, memory, changed: { _ in }, ended: { _ in ended(()) })
    }
}

/// No Windows, o gesto de pinça do trackpad chega como a roda com Ctrl, e um mouse comum faz o mesmo.
public struct MagnifyGesture: Gesture {
    public struct Value: Equatable, Sendable { public var magnification: CGFloat }
    public init() {}

    public func receive(_ pointer: SurfacePointer, _ memory: GestureMemory, changed: (Value) -> Void, ended: (Value) -> Void) -> Bool {
        guard pointer.phase == .scrolled, pointer.modifiers.contains(.control) else { return false }
        ended(Value(magnification: exp(pointer.scroll.height / 300)))
        return true
    }
}

/// Um valor que só vale enquanto o gesto dura.
@propertyWrapper public struct GestureState<Value>: DynamicProperty {
    @State private var value: Value
    private let rest: Value

    public init(wrappedValue: Value) {
        _value = State(wrappedValue: wrappedValue)
        rest = wrappedValue
    }

    public var wrappedValue: Value { value }
    public var projectedValue: Self { self }
    func set(_ value: Value) { self.value = value }
    func reset() { value = rest }

    public func update(with environment: EnvironmentValues, previousValue: Self?) {
        _value.update(with: environment, previousValue: previousValue?._value)
    }
}

// MARK: Ligação com as views

public enum HoverPhase: Equatable, Sendable { case active(CGPoint), ended }

extension View {
    public func gesture<G: Gesture>(_ gesture: G) -> some View { self.gesture(gesture, isEnabled: true) }

    public func gesture<G: Gesture>(_ gesture: G, isEnabled: Bool) -> some View {
        PointerArea(base: self) { pointer, memory in
            switch pointer.phase {
            case .began where pointer.button == .primary && isEnabled: memory.start = pointer
            case .moved, .ended, .scrolled: break
            default: return false
            }
            let isUsed = gesture.receive(pointer, memory, changed: { _ in }, ended: { _ in })
            if pointer.phase == .ended || pointer.phase == .scrolled {
                (memory.start, memory.hasBegun) = (nil, false)
                memory.resets.forEach { $0() }
                memory.resets = []
            }
            return isUsed
        }
    }

    public func onTapGesture(
        count: Int = 1, coordinateSpace: CoordinateSpace = .local, perform action: @escaping (CGPoint) -> Void
    ) -> some View { gesture(SpatialTapGesture(count: count).onEnded { action($0.location) }) }

    public func simultaneousGesture<G: Gesture>(_ gesture: G) -> some View { self.gesture(gesture) }

    public func onContinuousHover(
        coordinateSpace: CoordinateSpace = .local, perform action: @escaping (HoverPhase) -> Void
    ) -> some View {
        PointerArea(base: self) { pointer, _ in
            switch pointer.phase {
            case .hovered, .moved: action(.active(pointer.location))
            case .left: action(.ended)
            default: break
            }
            return false
        }
    }
}

private struct PointerArea<Base: View>: View {
    let base: Base
    let action: @MainActor (SurfacePointer, GestureMemory) -> Bool
    @State private var box = PointerBox()
    @Environment(\.isEnabled) private var isEnabled

    private var handler: (@MainActor (SurfacePointer) -> Bool)? {
        guard isEnabled else { return nil }
        return { [box, action] in action($0, box.memory) }
    }

    @ViewBuilder var body: some View {
        #if os(Windows)
        let _ = box.handler = handler
        Placed(base, box: box)
        #else
        base.background { Surface(content: SurfaceContent(pointer: handler)) }
        #endif
    }
}

@MainActor final class PointerBox: SwiftCrossUI.ObservableObject {
    let memory = GestureMemory()
    var handler: (@MainActor (SurfacePointer) -> Bool)? {
        didSet {
            #if os(Windows)
            reader?.handler = handler
            #endif
        }
    }
    #if os(Windows)
    var reader: PointerReader?
    #endif
}
