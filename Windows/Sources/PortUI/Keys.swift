import Foundation
import SwiftCrossUI

/// Entrega as teclas da janela à parte da tela que as pediu por último. Enquanto se digita em um campo, elas são dele.
@MainActor final class KeyCenter {
    static let shared = KeyCenter()

    final class Listener {
        /// Se quem ouve está em uso agora.
        var isActive = true
        var depth = 0
        var handle: ((KeyPress) -> Bool)?
        var windowChanged: ((Bool) -> Void)?
    }

    private var listeners: [Listener] = []
    /// Quantas folhas estão abertas. Só a de cima recebe teclas.
    var depth = 0 { didSet { usesTab = false } }
    /// Se a pessoa anda pelos botões com Tab desde que a folha de cima abriu ou fechou.
    var usesTab = false

    func add(_ listener: Listener) {
        if !listeners.contains(where: { $0 === listener }) { listeners.append(listener) }
    }

    func remove(_ listener: Listener) { listeners.removeAll { $0 === listener } }

    /// Devolve se alguém usou a tecla.
    func send(_ press: KeyPress) -> Bool {
        listeners.reversed().contains { $0.isActive && $0.depth >= depth && $0.handle?(press) == true }
    }

    /// Diz aos tabuleiros se a janela está na frente.
    var isWindowActive = true {
        didSet {
            guard isWindowActive != oldValue else { return }
            NSApp.isActive = isWindowActive
            for listener in listeners { listener.windowChanged?(isWindowActive) }
        }
    }
}

extension View {
    public func onKeyPress(phases: KeyPress.Phases = [.down, .repeat], action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        KeyView(base: self, phases: phases, action: action)
    }

    public func onKeyPress(_ key: KeyEquivalent, action: @escaping () -> KeyPress.Result) -> some View {
        onKeyPress { $0.key == key ? action() : .ignored }
    }

    public func onKeyPress(
        _ key: KeyEquivalent, phases: KeyPress.Phases, action: @escaping (KeyPress) -> KeyPress.Result
    ) -> some View {
        onKeyPress(phases: phases) { $0.key == key ? action($0) : .ignored }
    }

    public func onKeyPress(
        keys: Set<KeyEquivalent>, phases: KeyPress.Phases = [.down, .repeat], action: @escaping (KeyPress) -> KeyPress.Result
    ) -> some View {
        onKeyPress(phases: phases) { keys.contains($0.key) ? action($0) : .ignored }
    }

    /// Só aperta o botão; o Windows não mostra o atalho.
    func shortcut(_ key: KeyEquivalent, _ modifiers: EventModifiers, action: @escaping () -> Void) -> some View {
        onKeyPress(phases: .down) { press in
            // Ctrl chega como Control e Command juntos.
            guard press.key == key, press.modifiers.subtracting(.control) == modifiers.subtracting(.control) else { return .ignored }
            action()
            return .handled
        }
    }
}

private struct KeyView<Base: View>: View {
    let base: Base
    let phases: KeyPress.Phases
    let action: (KeyPress) -> KeyPress.Result
    @State private var listener = Box()
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.sheetDepth) private var depth

    final class Box: SwiftCrossUI.ObservableObject { let listener = KeyCenter.Listener() }

    var body: some View {
        let _ = connect()
        base
            .onAppear { KeyCenter.shared.add(listener.listener) }
            .onDisappear { KeyCenter.shared.remove(listener.listener) }
    }

    private func connect() {
        listener.listener.isActive = isEnabled
        listener.listener.depth = depth
        listener.listener.handle = { [phases, action] in phases.contains($0.phase) && action($0) == .handled }
    }
}

// MARK: Foco

/// Se quem o declara recebe as teclas. As teclas vão para a janela, então basta ela estar na frente.
@propertyWrapper public struct FocusState<Value: Hashable & Sendable>: DynamicProperty {
    @State private var value: Value

    public init() where Value == Bool { _value = State(wrappedValue: false) }

    public var wrappedValue: Value {
        get { value }
        nonmutating set { value = newValue }
    }
    public var projectedValue: Binding<Value> { $value }

    public func update(with environment: EnvironmentValues, previousValue: Self?) {
        _value.update(with: environment, previousValue: previousValue?._value)
    }
}

extension View {
    public func focused(_ isFocused: Binding<Bool>) -> some View { FocusedView(base: self, isFocused: isFocused) }

    /// Para o conteúdo de uma folha: enquanto ela está aberta, o que ficou atrás não recebe teclas.
    public func takesKeys() -> some View { SheetKeys(base: self) }
}

private struct FocusedView<Base: View>: View {
    let base: Base
    let isFocused: Binding<Bool>
    @State private var box = Box()

    final class Box: SwiftCrossUI.ObservableObject {
        let listener = KeyCenter.Listener()
        var hadFocus = false
    }

    var body: some View {
        let _ = box.listener.windowChanged = { [box, isFocused] isActive in
            if !isActive { box.hadFocus = isFocused.wrappedValue }
            if box.hadFocus { isFocused.wrappedValue = isActive }
        }
        base
            .onAppear { KeyCenter.shared.add(box.listener) }
            .onDisappear { KeyCenter.shared.remove(box.listener) }
    }
}

private struct SheetDepthKey: EnvironmentKey { static let defaultValue = 0 }

extension EnvironmentValues {
    var sheetDepth: Int {
        get { self[SheetDepthKey.self] }
        set { self[SheetDepthKey.self] = newValue }
    }
}

private struct SheetKeys<Base: View>: View {
    let base: Base
    @Environment(\.sheetDepth) private var depth

    var body: some View {
        base
            .environment(\.sheetDepth, depth + 1)
            .onAppear { KeyCenter.shared.depth += 1 }
            .onDisappear { KeyCenter.shared.depth -= 1 }
    }
}

public struct KeyboardShortcut: Sendable {
    let key: KeyEquivalent
    let modifiers: EventModifiers
    /// Enter, para o botão principal.
    public static let defaultAction = KeyboardShortcut(key: .return, modifiers: [])
    public static let cancelAction = KeyboardShortcut(key: .escape, modifiers: [])
}

extension Button {
    public func keyboardShortcut(_ key: KeyEquivalent, modifiers: EventModifiers = .command) -> some View {
        keyboardShortcut(KeyboardShortcut(key: key, modifiers: modifiers))
    }

    public func keyboardShortcut(_ shortcut: KeyboardShortcut) -> some View {
        self.shortcut(shortcut.key, shortcut.modifiers, action: press)
    }
}
