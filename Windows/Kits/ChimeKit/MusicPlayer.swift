import SuiteCore

/// Toca uma música sem fim. No Windows ainda fica em silêncio.
@MainActor
public final class MusicPlayer: TunePlayer {
    public var isPlaying = false
    public init(_ music: Music, seed: UInt64 = .random(in: .min ... .max)) {}
    public func rest() { isPlaying = false }
}
