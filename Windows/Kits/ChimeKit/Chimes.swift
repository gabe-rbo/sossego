import SuiteCore

/// Toca sons curtos. No Windows ainda fica em silêncio.
@MainActor
public final class Chimes: CuePlayer {
    public var isEnabled = false
    public init() {}
    public func play(_ voice: Voice, note: Int, volume: Float = 0.3) {}
    public func play(_ cue: Cue) {}
    public func rest() {}
}
