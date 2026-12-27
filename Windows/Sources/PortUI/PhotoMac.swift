#if os(macOS)
import AppKit

/// Só para desenvolver: com `SOSSEGO_FOTO=arquivo.png`, guarda a imagem da própria janela e termina, sem aparecer na tela.
@MainActor public enum Photo {
    public static func scheduleIfAsked() {
        guard let path = ProcessInfo.processInfo.environment["SOSSEGO_FOTO"] else { return }
        NotificationCenter.default.addObserver(forName: NSWindow.didUpdateNotification, object: nil, queue: .main) { note in
            let window = UncheckedBox(note.object as? NSWindow)
            MainActor.assumeIsolated { window.value?.setFrameOrigin(NSPoint(x: -20000, y: 0)) }
        }
        let delay = Double(ProcessInfo.processInfo.environment["SOSSEGO_ESPERA"] ?? "") ?? 1.5
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            MainActor.assumeIsolated {
                guard let view = NSApp.windows.first(where: \.isVisible)?.contentView,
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
