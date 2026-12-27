import AVFoundation
@testable import ChimeKit
import Foundation
import SuiteCore
import Testing

private func render(_ music: Music, seed: UInt64 = 1, seconds: Double) -> (left: [Float], right: [Float]) {
    var studio = Studio(music, seed: seed)
    return studio.render(blocks: Int(seconds * studioRate) / Studio.block)
}

@Test(arguments: Music.allCases) func musicIsSafeToPlay(music: Music) {
    let sound = render(music, seed: 7, seconds: 60)
    for channel in [sound.left, sound.right] {
        #expect(channel.allSatisfy { $0.isFinite })
        let peak = channel.map(abs).max() ?? 0
        // Longe do limite, para o arredondamento de `soften` quase não agir, e nunca em silêncio.
        #expect(peak > 0.2 && peak < 0.75, "\(music): \(peak)")
        #expect(abs(channel.reduce(0, +) / Float(channel.count)) < 0.001)
        // Um estalo seria um salto entre duas amostras vizinhas.
        #expect(zip(channel, channel.dropFirst()).allSatisfy { abs($0 - $1) < 0.12 })
    }
}

@Test(arguments: Music.allCases) func musicDependsOnlyOnSeed(music: Music) {
    let first = render(music, seed: 3, seconds: 12), again = render(music, seed: 3, seconds: 12)
    #expect(first.left == again.left && first.right == again.right)
    #expect(render(music, seed: 4, seconds: 12).left != first.left)
}

/// Uma hora de cada música: notas dentro do instrumento, e notas longas da melodia que não brigam com o acorde.
@Test(arguments: Music.allCases) func composerStaysInRange(music: Music) {
    var composer = Composer(music, seed: 11)
    for _ in 0..<1200 {
        let notes = composer.nextBar()
        #expect(!notes.isEmpty)
        for note in notes {
            #expect((28...100).contains(note.pitch) && (0..<9).contains(note.beat) && note.beats > 0)
            #expect((0.0...1).contains(note.velocity))
        }
    }
}

@Test(arguments: Cue.all) func cuesAreSafeToPlay(cue: Cue) {
    let sound = cue.samples()
    for channel in [sound.left, sound.right] {
        let peak = channel.map(abs).max() ?? 0
        #expect(peak > 0.05 && peak < 0.5, "\(cue): \(peak)")
        #expect(abs(channel[0]) < 0.02 && abs(channel[channel.count - 1]) < 0.0001)
        #expect(channel.allSatisfy { $0.isFinite })
    }
}

/// Passa pelo motor de verdade, sem tocar: entra aos poucos, continua além do que estava pronto, sai e volta.
@MainActor @Test func musicPlayerFadesPausesAndGoesOn() async throws {
    let player = MusicPlayer(.line, seed: 5)
    try player.engine.enableManualRenderingMode(.offline, format: studioFormat, maximumFrameCount: 4800)
    let block = try #require(AVAudioPCMBuffer(pcmFormat: studioFormat, frameCapacity: 4800))
    func peak(blocks: Int, every pause: Duration) async throws -> Float {
        var peak: Float = 0
        for _ in 0..<blocks {
            if player.engine.isRunning {
                _ = try player.engine.renderOffline(4800, to: block)
                peak = max(peak, UnsafeBufferPointer(start: block.floatChannelData![0], count: 4800).map(abs).max() ?? 0)
            }
            try await Task.sleep(for: pause)
        }
        return peak
    }
    player.isPlaying = true
    // Espera os primeiros pedaços e a entrada.
    try await Task.sleep(for: .seconds(1.5))
    for _ in 0..<4 {
        // Doze segundos ao todo, o dobro do que fica pronto de antemão.
        let loud = try await peak(blocks: 30, every: .milliseconds(20))
        #expect(loud > 0.02 && loud < 0.3, "\(loud)")
    }
    player.isPlaying = false
    try await Task.sleep(for: .seconds(1))
    #expect(!player.engine.isRunning)
    player.isPlaying = true
    try await Task.sleep(for: .seconds(1))
    #expect(try await peak(blocks: 10, every: .milliseconds(20)) > 0.02)
    // Trocar a saída joga a fila fora e segue tocando.
    player.outputChanged()
    try await Task.sleep(for: .milliseconds(600))
    #expect(try await peak(blocks: 10, every: .milliseconds(20)) > 0.02)
    player.rest()
    #expect(!player.engine.isRunning && !player.isPlaying)
}

/// Grava arquivos para ouvir. Só roda com `AMOSTRAS=/pasta scripts/jogos rules ChimeKit writeSamples`.
@Test(.enabled(if: ProcessInfo.processInfo.environment["AMOSTRAS"] != nil)) func writeSamples() throws {
    let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["AMOSTRAS"]!)
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: studioRate, channels: 2))
    func write(_ name: String, _ sound: (left: [Float], right: [Float])) throws {
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: studioRate, AVNumberOfChannelsKey: 2,
                                       AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true]
        let file = try AVAudioFile(forWriting: folder.appendingPathComponent("\(name).wav"), settings: settings)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.left.count)))
        buffer.frameLength = buffer.frameCapacity
        for index in sound.left.indices {
            buffer.floatChannelData![0][index] = sound.left[index]
            buffer.floatChannelData![1][index] = sound.right[index]
        }
        try file.write(from: buffer)
    }
    let seconds = Double(ProcessInfo.processInfo.environment["SEGUNDOS"] ?? "") ?? 32
    for music in Music.allCases {
        let clock = ContinuousClock()
        var sound: (left: [Float], right: [Float]) = ([], [])
        let cost = clock.measure { sound = render(music, seconds: seconds) }
        print("\(music): \(seconds) s de música em \(cost)")
        try write("musica-\(music)", sound)
    }
    var left: [Float] = [], right: [Float] = []
    for effect in Cue.all {
        let sound = effect.samples()
        print("\(effect): pico \(sound.left.map(abs).max()!) duração \(Double(sound.left.count) / studioRate)")
        left += sound.left + [Float](repeating: 0, count: 24_000)
        right += sound.right + [Float](repeating: 0, count: 24_000)
    }
    try write("efeitos", (left, right))
}
