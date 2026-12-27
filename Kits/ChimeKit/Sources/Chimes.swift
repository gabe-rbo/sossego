import AVFoundation
import SuiteCore

/// Toca sons curtos. Só liga o áudio do Mac no primeiro som. Nasce desligado; `sounds` o liga conforme o ajuste.
@MainActor
public final class Chimes: CuePlayer {
    public var isEnabled = false {
        didSet { if !isEnabled { rest() } }
    }

    struct Key: Hashable {
        let voice: Voice
        let note: Int
        let volume: Float
    }

    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private(set) lazy var engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var turn = 0
    private var cuePlayers: [AVAudioPlayerNode] = []
    private var cueTurn = 0
    /// Discretos, porque começam ligados.
    static let cueLevel: Float = 0.6
    /// Prontos uma vez, servem a todos os jogos.
    private static var cues: [Cue: AVAudioPCMBuffer] = [:]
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
        restLater()
    }

    /// Um efeito comum a toda a suíte. Na primeira vez ele é calculado fora da tela e toca assim que fica pronto.
    public func play(_ cue: Cue) {
        guard isEnabled else { return }
        if let buffer = Self.cues[cue] { return start(buffer) }
        Task { [weak self] in
            await Self.prepare(cue)
            if let self, self.isEnabled, let buffer = Self.cues[cue] { self.start(buffer) }
        }
    }

    static func prepare(_ cue: Cue) async {
        let sound = await Task.detached(priority: .userInitiated) { cue.samples() }.value
        if cues[cue] == nil { cues[cue] = stereoBuffer(sound.left.map { $0 * cueLevel }, sound.right.map { $0 * cueLevel }) }
    }

    private func start(_ buffer: AVAudioPCMBuffer) {
        guard wake() else { return }
        cueTurn = (cueTurn + 1) % cuePlayers.count
        let player = cuePlayers[cueTurn]
        player.stop()
        player.scheduleBuffer(buffer, completionHandler: nil)
        player.play()
        restLater()
    }

    /// Sem sons por um tempo, o áudio para de gastar energia.
    private func restLater() {
        quiet?.cancel()
        quiet = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { self?.rest() }
        }
    }

    public func rest() {
        quiet?.cancel()
        if !players.isEmpty, engine.isRunning { engine.pause() }
    }

    private func wake() -> Bool {
        if players.isEmpty {
            players = (0..<10).map { _ in AVAudioPlayerNode() }
            for player in players {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: Self.format)
            }
            cuePlayers = (0..<6).map { _ in AVAudioPlayerNode() }
            for player in cuePlayers {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: studioFormat)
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

let studioFormat = AVAudioFormat(standardFormatWithSampleRate: studioRate, channels: 2)!

func stereoBuffer(_ left: [Float], _ right: [Float]) -> AVAudioPCMBuffer? {
    guard let buffer = AVAudioPCMBuffer(pcmFormat: studioFormat, frameCapacity: AVAudioFrameCount(left.count)),
          let channels = buffer.floatChannelData else { return nil }
    left.withUnsafeBufferPointer { channels[0].update(from: $0.baseAddress!, count: left.count) }
    right.withUnsafeBufferPointer { channels[1].update(from: $0.baseAddress!, count: left.count) }
    buffer.frameLength = buffer.frameCapacity
    return buffer
}
