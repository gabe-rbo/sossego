import AVFoundation
@testable import ChimeKit
import Testing

@Test(arguments: [Voice.pluck, .bell, .wood, .low]) func tonesAreSafeToPlay(voice: Voice) {
    for note in stride(from: 36, through: 100, by: 8) {
        let samples = voice.samples(note: note)
        let peak = samples.map(abs).max() ?? 0
        #expect(peak > 0.2 && peak <= 1, "\(voice) \(note): \(peak)")
        // Começa e termina em silêncio, sem estalo.
        #expect(abs(samples[0]) < 0.001 && abs(samples[samples.count - 1]) < 0.01)
        #expect(samples.allSatisfy { $0.isFinite })
    }
}

@Test func pentatonicClimbsAcrossOctaves() {
    let notes = (-5...5).map { pentatonic($0) }
    #expect(notes == [48, 50, 52, 55, 57, 60, 62, 64, 67, 69, 72])
}

/// Passa pelo motor de áudio de verdade, sem tocar nada: o volume pedido vale desde o ataque, em qualquer tocador.
@MainActor @Test func everyChimeStartsAtItsVolume() throws {
    let chimes = Chimes()
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
    try chimes.engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
    let block = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096))
    func peak(_ volume: Float) throws -> Float {
        chimes.play(.wood, note: 74, volume: volume)
        var peak: Float = 0
        for _ in 0..<5 {
            _ = try chimes.engine.renderOffline(4096, to: block)
            let samples = UnsafeBufferPointer(start: block.floatChannelData![0], count: Int(block.frameLength))
            peak = max(peak, samples.map(abs).max() ?? 0)
        }
        return peak
    }
    // Desligado, o motor nem acorda.
    chimes.play(.wood, note: 74, volume: 0.4)
    #expect(!chimes.engine.isRunning)
    chimes.isEnabled = true
    let loud = try peak(0.4)
    #expect(loud > 0.1)
    // Mais sons que tocadores, alternando o volume.
    for index in 0..<25 {
        let volume: Float = index % 3 == 0 ? 0.4 : 0.08
        let measured = try peak(volume)
        #expect(abs(measured - loud * volume / 0.4) < 0.005, "som \(index): \(measured)")
    }
}
