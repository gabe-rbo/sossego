#if os(Windows)
import Foundation
import SwiftCrossUI
import WinDraw
import WinSDK
import WinUI
import WinUIBackend

extension View {
    /// Na view de fora da janela: leva as teclas aos jogos.
    public func sendsKeys() -> some View { inspectWindow { WindowKeys.start($0) } }
}

/// O WinUI só entrega teclas a quem tem o foco, e um tabuleiro desenhado não o tem. Aqui elas são lidas antes dele.
@MainActor private enum WindowKeys {
    private static weak var window: WinUI.Window?
    private static var hook: HHOOK?

    static func start(_ window: WinUI.Window) {
        guard hook == nil else { return }
        self.window = window
        MainQueueWaker.start(on: window.dispatcherQueue)
        // Na volta seguinte da fila, para valer sobre o tamanho que o SwiftCrossUI dá à janela.
        _ = try? window.dispatcherQueue.tryEnqueue { _ = wd_window_fit(1096, 780, 736, 600) }
        // Só para desenvolver: quanto a primeira tela demora, contado desde que o programa começou.
        if ProcessInfo.processInfo.environment["SOSSEGO_MEDIR"] != nil {
            _ = try? window.dispatcherQueue.tryEnqueue(.low) {
                var (made, exited, kernel, user, now) = (FILETIME(), FILETIME(), FILETIME(), FILETIME(), FILETIME())
                GetProcessTimes(GetCurrentProcess(), &made, &exited, &kernel, &user)
                GetSystemTimePreciseAsFileTime(&now)
                func ticks(_ time: FILETIME) -> UInt64 { UInt64(time.dwHighDateTime) << 32 | UInt64(time.dwLowDateTime) }
                FileHandle.standardError.write(Data("medida: abriu em \((ticks(now) - ticks(made)) / 10_000) ms, em \(Int(ProcessInfo.processInfo.systemUptime * 1000))\n".utf8))
            }
        }
        let icon = Bundle.main.bundleURL.appendingPathComponent("Sossego.ico").path(percentEncoded: false)
        if FileManager.default.fileExists(atPath: icon) {
            // O caminho vem com barras do Swift; o Windows só aceita as dele aqui.
            let path = icon.replacingOccurrences(of: "/", with: "\\")
            try? window.appWindow.setIcon(path.hasPrefix("\\") ? String(path.dropFirst()) : path)
        }
        window.activated.addHandler { _, event in
            KeyCenter.shared.isWindowActive = event?.windowActivationState != .deactivated
        }
        hook = SetWindowsHookExW(WH_KEYBOARD, { code, key, flags in
            // Outros códigos são só consultas à mesma tecla.
            let isUsed = code == HC_ACTION && MainActor.assumeIsolated { WindowKeys.receive(UInt32(key), Int(flags)) }
            return isUsed ? 1 : CallNextHookEx(nil, code, key, flags)
        }, nil, GetCurrentThreadId())
    }

    /// Devolve se um jogo usou a tecla.
    private static func receive(_ code: UInt32, _ flags: Int) -> Bool {
        if code == 0x09 { KeyCenter.shared.usesTab = true }
        if let root = window?.content?.xamlRoot, let focused = FocusManager.getFocusedElement(root) {
            if focused is TextBox || focused is PasswordBox { return false }
            // Quem anda pela janela com Tab aperta os botões com espaço ou Enter. O Windows também põe o foco no primeiro
            // botão de uma folha que se abre, sem ninguém pedir: ali, Enter apertaria "Pular" no tutorial.
            if [0x20, 0x0D].contains(code), KeyCenter.shared.usesTab, let control = focused as? Control, control.focusState == .keyboard { return false }
        }
        guard let (key, characters) = read(code) else { return false }
        let (isUp, wasDown) = (flags & 1 << 31 != 0, flags & 1 << 30 != 0)
        return KeyCenter.shared.send(KeyPress(
            key: key, characters: characters, modifiers: .pressed, phase: isUp ? .up : wasDown ? .repeat : .down))
    }

    private static let special: [UInt32: KeyEquivalent] = [
        0x26: .upArrow, 0x28: .downArrow, 0x25: .leftArrow, 0x27: .rightArrow, 0x2E: .deleteForward, 0x24: .home,
        0x23: .end, 0x21: .pageUp, 0x22: .pageDown, 0x08: .delete, 0x1B: .escape, 0x0D: .return, 0x20: .space, 0x09: .tab,
    ]

    /// A tecla e o que ela escreve no teclado da pessoa, seja ABNT2 ou outro.
    private static func read(_ code: UInt32) -> (KeyEquivalent, String)? {
        if let key = special[code] { return (key, String(key.character)) }
        func text(_ held: [Int32]) -> String {
            var state = [UInt8](repeating: 0, count: 256)
            for key in held { state[Int(key)] = 0x80 }
            var buffer = [WCHAR](repeating: 0, count: 8)
            // O 4 impede que a consulta estrague um acento que a pessoa está digitando.
            let count = ToUnicode(UINT(code), MapVirtualKeyW(UINT(code), 0), state, &buffer, 8, 4)
            return count > 0 ? String(decoding: buffer.prefix(Int(count)), as: UTF16.self) : ""
        }
        guard let plain = text([]).first else { return nil }
        return (KeyEquivalent(plain), text(EventModifiers.pressed.contains(.shift) ? [0x10] : []))
    }
}

extension EventModifiers {
    /// O que está apertado agora.
    static var pressed: EventModifiers {
        func isDown(_ key: Int32) -> Bool { GetKeyState(key) < 0 }
        var result: EventModifiers = []
        if isDown(0x10) { result.insert(.shift) }
        if isDown(0x11) { result.formUnion([.control, .command]) }
        if isDown(0x12) { result.insert(.option) }
        return result
    }
}
#endif
