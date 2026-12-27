#if os(Windows)
import Foundation
import WinAppSDK
import WinSDK

/// Sem isto, o que uma `Task` manda para a thread principal espera até um segundo: a janela só olha a fila do Swift
/// de tempos em tempos. Aqui, uma thread dorme até a fila ter algo e acorda a janela na hora.
@MainActor enum MainQueueWaker {
    private typealias HandleGetter = @convention(c) () -> HANDLE?
    private typealias Drain = @convention(c) (UnsafeMutableRawPointer?) -> Void
    private static var isRunning = false

    static func start(on queue: WinAppSDK.DispatcherQueue) {
        // `SOSSEGO_SEM_FILA` desliga isto, para comparar.
        guard !isRunning, ProcessInfo.processInfo.environment["SOSSEGO_SEM_FILA"] == nil else { return }
        // As mesmas funções que o laço de eventos do Foundation usa.
        guard let library = GetModuleHandleW("dispatch.dll".wide),
            let getter = GetProcAddress(library, "_dispatch_get_main_queue_handle_4CF"),
            let drainer = GetProcAddress(library, "_dispatch_main_queue_callback_4CF"),
            let signal = unsafeBitCast(getter, to: HandleGetter.self)(),
            let done = CreateEventW(nil, false, false, nil)
        else { return }
        isRunning = true
        let parts = UncheckedBox((queue: queue, signal: signal, done: done, drain: unsafeBitCast(drainer, to: Drain.self)))
        let thread = Thread {
            let (queue, signal, done, drain) = parts.value
            while WaitForSingleObject(signal, INFINITE) == WAIT_OBJECT_0 {
                let isQueued = (try? queue.tryEnqueue {
                    drain(nil)
                    SetEvent(done)
                }) ?? false
                // A janela fechou.
                guard isQueued else { return }
                WaitForSingleObject(done, INFINITE)
            }
        }
        thread.name = "Fila principal"
        thread.start()
    }
}

extension String {
    fileprivate var wide: [WCHAR] { Array(utf16) + [0] }
}
#endif
