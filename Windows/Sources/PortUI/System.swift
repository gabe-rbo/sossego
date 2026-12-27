import Foundation

/// O pouco do AppKit que a parte comum usa.
@MainActor public final class NSApplication {
    public static let willTerminateNotification = Notification.Name("SossegoVaiFechar")
    /// Se a janela está na frente.
    public internal(set) var isActive = true
    /// O gesto que uma view está recebendo agora.
    public internal(set) var currentEvent: NSEvent?
}

@MainActor public let NSApp = NSApplication()

public enum NSMenu {
    public static let didBeginTrackingNotification = Notification.Name("SossegoAbriuMenu")
}

/// O toque na mão só existe nos trackpads da Apple.
@MainActor public enum NSHapticFeedbackManager {
    public enum FeedbackPattern { case generic, alignment, levelChange }
    public enum PerformanceTime { case now, drawCompleted }
    public struct Performer { public func perform(_ pattern: FeedbackPattern, performanceTime: PerformanceTime) {} }
    public static let defaultPerformer = Performer()
}
