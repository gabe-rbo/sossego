import SuiteCore

/// Toca uma música sem fim, calculada aos poucos fora da tela.
@MainActor
public final class MusicPlayer: TunePlayer {
    public var isPlaying = false {
        didSet {
            guard isPlaying != oldValue else { return }
            isPlaying ? enter() : leave()
        }
    }

    /// Fica atrás dos efeitos: os dois somados não passam do limite.
    private static let level: Float = 0.45
    private static let blocksPerPiece = 188  // cerca de 2 s
    private static let piecesAhead = 3

    private let music: Music
    private let seed: UInt64
    private var output: SoundOutput?
    private var volume: Float = 0
    private var writer: Writer?
    private var fade: Task<Void, Never>?
    private var filling: Task<Void, Never>?

    public init(_ music: Music, seed: UInt64 = .random(in: .min ... .max)) {
        self.music = music
        self.seed = seed
    }

    public func rest() {
        isPlaying = false
        fade?.cancel()
        filling?.cancel()
        (writer, output, volume) = (nil, nil, 0)
    }

    private func enter() {
        if output == nil {
            output = SoundOutput(voices: [(1, studioRate, 2)])
            output?.setVolume(0)
        }
        guard let output, output.start() else { return }
        let writer = writer ?? Writer(Studio(music, seed: seed))
        self.writer = writer
        fill(output, writer)
        slide(to: Self.level)
    }

    private func leave() {
        slide(to: 0) { [weak self] in
            self?.filling?.cancel()
            self?.output?.stop()
        }
    }

    /// Meio segundo de entrada ou saída.
    private func slide(to target: Float, then finish: @escaping () -> Void = {}) {
        fade?.cancel()
        let origin = volume
        fade = Task { [weak self] in
            for step in 1...25 {
                try? await Task.sleep(for: .milliseconds(20))
                guard !Task.isCancelled, let self else { return }
                self.volume = origin + (target - origin) * Float(step) / 25
                self.output?.setVolume(self.volume)
            }
            finish()
        }
    }

    /// Mantém alguns segundos prontos à frente.
    private func fill(_ output: SoundOutput, _ writer: Writer) {
        let before = filling
        before?.cancel()
        filling = Task { [weak self] in
            // Um trecho que ainda estava sendo calculado entra na fila antes dos próximos.
            await before?.value
            while !Task.isCancelled, self != nil {
                if output.queued(on: 0) < Self.piecesAhead {
                    let piece = await writer.next(blocks: Self.blocksPerPiece)
                    output.queue(interleaved(piece.left, piece.right), frames: piece.left.count, on: 0)
                } else {
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
        }
    }

    /// Calcula fora da thread principal, um pedaço por vez.
    private actor Writer {
        private var studio: Studio
        init(_ studio: Studio) { self.studio = studio }

        func next(blocks: Int) -> (left: [Float], right: [Float]) { studio.render(blocks: blocks) }
    }
}
