import AVFoundation

/// Toca sons curtos. Nasce desligado e só liga o áudio do Mac no primeiro som.
@MainActor
public final class Chimes {
    public var isEnabled = false {
        didSet { if !isEnabled { rest() } }
    }

    struct Key: Hashable {
        let voice: Voice
        let note: Int
        let volume: Float
    }

    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var turn = 0
    private var buffers: [Key: AVAudioPCMBuffer] = [:]
    private var quiet: Task<Void, Never>?

    public init() {}

    public func play(_ voice: Voice, note: Int, volume: Float = 0.3) {
        guard isEnabled, wake(), let buffer = buffer(Key(voice: voice, note: note, volume: volume)) else { return }
        turn = (turn + 1) % players.count
        let player = players[turn]
        player.stop()
        player.scheduleBuffer(buffer, completionHandler: nil)
        player.play()
        // Sem sons por um tempo, o áudio para de gastar energia.
        quiet?.cancel()
        quiet = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { self?.rest() }
        }
    }

    public func rest() {
        quiet?.cancel()
        if engine.isRunning { engine.pause() }
    }

    private func wake() -> Bool {
        if players.isEmpty {
            players = (0..<10).map { _ in AVAudioPlayerNode() }
            for player in players {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: Self.format)
            }
        }
        if !engine.isRunning { try? engine.start() }
        return engine.isRunning
    }

    /// O volume vai nas amostras. Em `player.volume` ele desliza do valor anterior até o novo, e o começo do som
    /// saía até dez vezes mais alto que o pedido.
    func buffer(_ key: Key) -> AVAudioPCMBuffer? {
        if let buffer = buffers[key] { return buffer }
        let samples = key.voice.samples(note: key.note)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        for index in samples.indices { channel[index] = samples[index] * key.volume }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        buffers[key] = buffer
        return buffer
    }
}
