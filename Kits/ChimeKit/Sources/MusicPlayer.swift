import AVFoundation
import SuiteCore

/// Toca uma música sem fim, calculada aos poucos fora da tela.
///
/// Tem o próprio motor de áudio: os efeitos desligam o deles depois de uns segundos em silêncio, e a música não
/// pode parar junto.
@MainActor
public final class MusicPlayer: TunePlayer {
    public var isPlaying = false {
        didSet {
            guard isPlaying != oldValue else { return }
            isPlaying ? enter() : leave()
        }
    }

    /// Fica atrás dos efeitos: os dois somados não passam do limite.
    static let level: Float = 0.45
    private static let blocksPerPiece = 188  // cerca de 2 s
    private static let piecesAhead = 3

    // Só existem depois do primeiro pedido de música.
    private(set) lazy var engine = AVAudioEngine()
    private lazy var player = AVAudioPlayerNode()
    private var isReady = false
    private let music: Music
    private let seed: UInt64
    private var writer: Writer?
    private var queued = 0
    private var isFilling = false
    /// Muda quando a fila é jogada fora, para ignorar o que ainda vinha dela.
    private var epoch = 0
    private var fade: Task<Void, Never>?
    private var watcher: Task<Void, Never>?

    public init(_ music: Music, seed: UInt64 = .random(in: .min ... .max)) {
        self.music = music
        self.seed = seed
    }

    public func rest() {
        isPlaying = false
        fade?.cancel()
        watcher?.cancel()
        watcher = nil
        epoch += 1
        queued = 0
        isFilling = false
        writer = nil
        guard isReady else { return }
        player.stop()
        engine.stop()
    }

    private func enter() {
        fade?.cancel()
        if !isReady {
            isReady = true
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: studioFormat)
            engine.mainMixerNode.outputVolume = 0
        }
        if writer == nil { writer = Writer(Studio(music, seed: seed)) }
        watchOutput()
        guard start() else { return }
        fill()
        slide(to: Self.level)
    }

    private func leave() {
        guard isReady else { return }
        slide(to: 0) { [weak self] in
            self?.player.pause()
            self?.engine.pause()
        }
    }

    private func start() -> Bool {
        if !engine.isRunning { try? engine.start() }
        guard engine.isRunning else { return false }
        player.play()
        return true
    }

    /// Meio segundo de entrada ou saída.
    private func slide(to target: Float, then finish: @escaping () -> Void = {}) {
        fade?.cancel()
        let mixer = engine.mainMixerNode
        fade = Task {
            let origin = mixer.outputVolume
            for step in 1...25 {
                try? await Task.sleep(for: .milliseconds(20))
                if Task.isCancelled { return }
                mixer.outputVolume = origin + (target - origin) * Float(step) / 25
            }
            finish()
        }
    }

    /// Mantém alguns segundos prontos à frente.
    private func fill() {
        guard !isFilling, queued < Self.piecesAhead, let writer else { return }
        isFilling = true
        let ticket = epoch
        Task { [weak self] in
            let piece = await writer.next(blocks: Self.blocksPerPiece)
            guard let self, self.epoch == ticket else { return }
            self.isFilling = false
            guard let buffer = stereoBuffer(piece.left, piece.right) else { return }
            self.enqueue(buffer, ticket)
            self.fill()
        }
    }

    private func enqueue(_ buffer: AVAudioPCMBuffer, _ ticket: Int) {
        queued += 1
        player.scheduleBuffer(buffer) { [weak self] in
            Task { @MainActor in
                guard let self, self.epoch == ticket else { return }
                self.queued -= 1
                self.fill()
            }
        }
    }

    /// Trocar de fone ou de conversor para o motor. A música volta na saída nova.
    private func watchOutput() {
        guard watcher == nil else { return }
        watcher = Task { [weak self, engine] in
            for await _ in NotificationCenter.default.notifications(named: .AVAudioEngineConfigurationChange, object: engine).map({ _ in () }) {
                self?.outputChanged()
            }
        }
    }

    func outputChanged() {
        epoch += 1
        queued = 0
        isFilling = false
        player.stop()
        if isPlaying, start() { fill() }
    }

    /// Calcula fora da thread principal, um pedaço por vez.
    private actor Writer {
        private var studio: Studio
        init(_ studio: Studio) { self.studio = studio }

        func next(blocks: Int) -> (left: [Float], right: [Float]) { studio.render(blocks: blocks) }
    }
}
