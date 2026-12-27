import SuiteCore

/// Toca sons curtos. Só abre a saída de som no primeiro deles. Nasce desligado; `sounds` o liga conforme o ajuste.
@MainActor
public final class Chimes: CuePlayer {
    public var isEnabled = false {
        didSet { if !isEnabled { rest() } }
    }

    private struct Key: Hashable {
        let voice: Voice
        let note: Int
        let volume: Float
    }

    private static let (noteVoices, cueVoices) = (10, 6)
    /// Discretos, porque começam ligados.
    private static let cueLevel: Float = 0.6
    /// Prontos uma vez, servem a todos os jogos.
    private static var cues: [Cue: [Float]] = [:]
    private var notes: [Key: [Float]] = [:]
    private var output: SoundOutput?
    private var isOpen = false
    private var turn = 0
    private var cueTurn = 0
    private var quiet: Task<Void, Never>?

    public init() {}

    public func play(_ voice: Voice, note: Int, volume: Float = 0.3) {
        guard isEnabled else { return }
        let key = Key(voice: voice, note: note, volume: volume)
        let samples = notes[key] ?? voice.samples(note: note).map { $0 * volume }
        notes[key] = samples
        turn = (turn + 1) % Self.noteVoices
        start(samples, frames: samples.count, on: turn)
    }

    /// Um efeito comum a toda a suíte. Na primeira vez ele é calculado fora da tela e toca assim que fica pronto.
    public func play(_ cue: Cue) {
        guard isEnabled else { return }
        if let samples = Self.cues[cue] { return start(samples) }
        Task { [weak self] in
            let sound = await Task.detached(priority: .userInitiated) { cue.samples() }.value
            Self.cues[cue] = interleaved(sound.left, sound.right, level: Self.cueLevel)
            if let self, self.isEnabled, let samples = Self.cues[cue] { self.start(samples) }
        }
    }

    private func start(_ samples: [Float]) {
        cueTurn = (cueTurn + 1) % Self.cueVoices
        start(samples, frames: samples.count / 2, on: Self.noteVoices + cueTurn)
    }

    private func start(_ samples: [Float], frames: Int, on voice: Int) {
        if !isOpen {
            isOpen = true
            output = SoundOutput(voices: [(Self.noteVoices, 44_100, 1), (Self.cueVoices, studioRate, 2)])
        }
        guard let output, output.start() else { return }
        output.clear(voice)
        output.queue(samples, frames: frames, on: voice)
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
        output?.stop()
    }
}
