import Foundation

/// O pouco do AppKit que a parte comum usa.
@MainActor public final class NSApplication {
    public static let willTerminateNotification = Notification.Name("SossegoVaiFechar")
    /// Se a janela está na frente.
    public internal(set) var isActive = true
}

@MainActor public let NSApp = NSApplication()

public enum NSMenu {
    public static let didBeginTrackingNotification = Notification.Name("SossegoAbriuMenu")
}
