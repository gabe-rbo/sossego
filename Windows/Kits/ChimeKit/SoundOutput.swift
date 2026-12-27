#if os(Windows)
import WinSound
#endif

/// A saída de som do computador, com algumas vozes que tocam ao mesmo tempo. Fora do Windows, fica em silêncio.
@MainActor final class SoundOutput {
    #if os(Windows)
    private nonisolated(unsafe) let engine: OpaquePointer
    private var voices: [OpaquePointer] = []

    /// `nil` se não há por onde tocar.
    init?(voices: [(count: Int, rate: Double, channels: Int)]) {
        guard let engine = ws_engine_create() else { return nil }
        self.engine = engine
        for kind in voices {
            for _ in 0..<kind.count {
                guard let voice = ws_voice_create(engine, Float(kind.rate), Int32(kind.channels)) else { continue }
                self.voices.append(voice)
            }
        }
        // Todas ou nenhuma: quem toca conta com a ordem delas.
        guard self.voices.count == voices.reduce(0, { $0 + $1.count }) else {
            ws_engine_destroy(engine)
            return nil
        }
    }

    deinit { ws_engine_destroy(engine) }

    func start() -> Bool { ws_engine_start(engine) != 0 }
    func stop() { ws_engine_stop(engine) }
    func setVolume(_ volume: Float) { ws_engine_volume(engine, volume) }
    func queue(_ samples: [Float], frames: Int, on voice: Int) { ws_voice_queue(voices[voice], samples, Int32(frames)) }
    func queued(on voice: Int) -> Int { Int(ws_voice_queued(voices[voice])) }
    func clear(_ voice: Int) { ws_voice_clear(voices[voice]) }
    #else
    init?(voices: [(count: Int, rate: Double, channels: Int)]) { return nil }
    func start() -> Bool { false }
    func stop() {}
    func setVolume(_ volume: Float) {}
    func queue(_ samples: [Float], frames: Int, on voice: Int) {}
    func queued(on voice: Int) -> Int { 0 }
    func clear(_ voice: Int) {}
    #endif
}

/// Os dois canais alternados, como o Windows os quer.
func interleaved(_ left: [Float], _ right: [Float], level: Float = 1) -> [Float] {
    var result = [Float](repeating: 0, count: left.count * 2)
    for index in left.indices {
        result[2 * index] = left[index] * level
        result[2 * index + 1] = right[index] * level
    }
    return result
}
