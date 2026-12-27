#if os(macOS)
import AppKit

/// Só para desenvolver: com `SOSSEGO_FOTO=arquivo.png`, guarda a imagem da própria janela e termina, sem aparecer na tela.
@MainActor public enum Photo {
    /// A folha aberta, se há uma; senão, a janela.
    private static var front: NSWindow? {
        let window = AppKit.NSApplication.shared.windows.first(where: \.isVisible)
        return window?.attachedSheet ?? window
    }

    private static func click(_ x: Double, _ y: Double) {
        guard let window = front, let view = window.contentView else { return }
        func event(_ type: AppKit.NSEvent.EventType) -> AppKit.NSEvent? {
            .mouseEvent(
                with: type, location: CGPoint(x: x, y: view.bounds.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        }
        // Um botão espera pelo soltar dentro do apertar; por isso o soltar vai antes para a fila.
        if let up = event(.leftMouseUp) { AppKit.NSApplication.shared.postEvent(up, atStart: false) }
        if let down = event(.leftMouseDown) { window.sendEvent(down) }
    }

    public static func scheduleIfAsked() {
        guard let path = ProcessInfo.processInfo.environment["SOSSEGO_FOTO"] else { return }
        NotificationCenter.default.addObserver(forName: NSWindow.didUpdateNotification, object: nil, queue: .main) { note in
            let window = UncheckedBox(note.object as? NSWindow)
            MainActor.assumeIsolated { window.value?.setFrameOrigin(NSPoint(x: -20000, y: 0)) }
        }
        // `SOSSEGO_TECLAS` aperta estas teclas antes: < > ^ v são as setas.
        for (index, letter) in (ProcessInfo.processInfo.environment["SOSSEGO_TECLAS"] ?? "").enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1 + Double(index) * 0.05) {
                MainActor.assumeIsolated {
                    let arrows: [Character: KeyEquivalent] = ["<": .leftArrow, ">": .rightArrow, "^": .upArrow, "v": .downArrow]
                    let key = arrows[letter] ?? KeyEquivalent(letter)
                    for phase in [KeyPress.Phases.down, .up] {
                        _ = KeyCenter.shared.send(KeyPress(key: key, characters: String(letter), modifiers: [], phase: phase))
                    }
                }
            }
        }
        // "300,20 500,40": cliques, um por segundo, em pontos a partir do canto de cima da janela.
        let clicks = (ProcessInfo.processInfo.environment["SOSSEGO_CLIQUES"] ?? "").split(separator: " ")
        for (index, place) in clicks.enumerated() {
            let numbers = place.split(separator: ",").compactMap { Double($0) }
            guard numbers.count == 2 else { continue }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5 + Double(index)) { MainActor.assumeIsolated { click(numbers[0], numbers[1]) } }
        }
        let delay = Double(ProcessInfo.processInfo.environment["SOSSEGO_ESPERA"] ?? "") ?? 1.5
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            MainActor.assumeIsolated {
                guard let view = AppKit.NSApplication.shared.windows.first(where: \.isVisible)?.contentView,
                    let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)
                else { exit(1) }
                view.cacheDisplay(in: view.bounds, to: image)
                try? image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                exit(0)
            }
        }
    }
}
#endif
