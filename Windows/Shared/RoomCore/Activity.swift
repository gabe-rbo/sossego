#if os(Windows)
import Foundation
import WinSDK

/// O mesmo pedido do Mac para o computador não dormir enquanto outros jogadores dependem dele.
extension ProcessInfo {
    struct ActivityOptions: OptionSet {
        let rawValue: Int
        static let userInitiated = Self(rawValue: 1)
        /// Quem só joga na sala de outro pode deixar o computador dormir.
        static let userInitiatedAllowingIdleSystemSleep = Self(rawValue: 2)
    }

    func beginActivity(options: ActivityOptions, reason: String) -> any NSObjectProtocol {
        if options.contains(.userInitiated) {
            SetThreadExecutionState(EXECUTION_STATE(bitPattern: Int32(truncatingIfNeeded: 0x8000_0001)))
        }
        return NSObject()
    }

    func endActivity(_ activity: any NSObjectProtocol) {
        SetThreadExecutionState(EXECUTION_STATE(bitPattern: Int32(truncatingIfNeeded: 0x8000_0000)))
    }
}
#endif
