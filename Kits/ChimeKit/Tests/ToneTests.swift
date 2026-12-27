import ChimeKit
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
