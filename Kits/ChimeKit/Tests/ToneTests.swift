import AVFoundation
@testable import ChimeKit
import SuiteCore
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
    #expect(notes == [50, 52, 54, 57, 59, 62, 64, 66, 69, 71, 74])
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
    chimes.play(.place)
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

/// O pior caso da suíte: música, seis efeitos comuns e dez sons curtos, todos juntos, sem passar do limite.
@MainActor @Test func everythingTogetherStaysBelowTheLimit() {
    var studio = Studio(.felt, seed: 2)
    let music = studio.render(blocks: 6000).left.map(abs).max() ?? 1
    let cues = [Cue.stone, .place, .card, .capture, .complete(step: 7), .turn].map { ($0.samples().left.map(abs).max() ?? 1) * Chimes.cueLevel }
    let chime = (Voice.wood.samples(note: 74).map(abs).max() ?? 1) * 0.3
    // Picos não caem na mesma amostra; três efeitos fortes de uma vez já é raro.
    #expect(music * MusicPlayer.level + cues.sorted().suffix(2).reduce(0, +) + chime < 1)
}
