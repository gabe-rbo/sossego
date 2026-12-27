#if os(macOS)
import AppKit
import SwiftCrossUI

extension View {
    /// Na view de fora da janela: leva as teclas aos jogos.
    public func sendsKeys() -> some View { onAppear { MacKeys.start() } }
}

@MainActor private enum MacKeys {
    static var monitor: Any?

    static func start() {
        guard monitor == nil else { return }
        monitor = AppKit.NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
            if event.window?.firstResponder is NSText { return event }
            guard let character = event.charactersIgnoringModifiers?.lowercased().first else { return event }
            let press = KeyPress(
                key: KeyEquivalent(character), characters: event.characters ?? "",
                modifiers: EventModifiers(event.modifierFlags),
                phase: event.type == .keyUp ? .up : event.isARepeat ? .repeat : .down)
            return KeyCenter.shared.send(press) ? nil : event
        }
        let center = NotificationCenter.default
        for (name, isActive) in [
            (AppKit.NSApplication.didBecomeActiveNotification, true),
            (AppKit.NSApplication.didResignActiveNotification, false),
        ] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { KeyCenter.shared.isWindowActive = isActive }
            }
        }
    }
}
#endif
