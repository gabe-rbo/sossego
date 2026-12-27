import Foundation
import SwiftCrossUI
#if os(Windows)
import WindowsFoundation
// `rendering` é uma variável global no WinUI, usada só na thread principal.
@preconcurrency import WinUI
#endif

/// Relógio dos jogos em tempo real, um passo por quadro da tela e no máximo 60 por segundo. Parado, não gasta nada.
public struct FrameClock: View {
    let isRunning: Bool
    let onFrame: (Swift.Duration) -> Void
    @State private var ticker = Ticker()

    public init(isRunning: Bool, onFrame: @escaping (Swift.Duration) -> Void) { (self.isRunning, self.onFrame) = (isRunning, onFrame) }

    public var body: some View {
        let _ = ticker.onFrame = onFrame
        Color.clear
            .whenChanged(of: isRunning, initial: true) { ticker.isRunning = isRunning }
            .onDisappear { ticker.isRunning = false }
    }
}

/// Só para desenvolver: com `SOSSEGO_MEDIR`, conta na saída de erros o tempo entre os quadros e quanto uma resposta
/// calculada fora da thread principal demora a chegar.
@MainActor private final class Meter {
    static let shared = ProcessInfo.processInfo.environment["SOSSEGO_MEDIR"] == nil ? nil : Meter()
    private var frames: [Swift.Duration] = []
    private var total = Swift.Duration.zero

    func count(_ interval: Swift.Duration) {
        frames.append(interval)
        total += interval
        guard total > .seconds(2) else { return }
        let sorted = frames.map { $0 / .milliseconds(1) }.sorted()
        (frames, total) = ([], .zero)
        Task.detached {
            let sent = ContinuousClock.now
            await MainActor.run {
                let wait = (ContinuousClock.now - sent) / .milliseconds(1)
                let line = [sorted[sorted.count / 2], sorted[sorted.count * 19 / 20], sorted[sorted.count - 1], wait].map { String(format: "%.1f", $0) }.joined(separator: " ")
                FileHandle.standardError.write(Data("medida: quadro do meio, 95% e pior; espera (ms): \(line)\n".utf8))
            }
        }
    }
}

@MainActor final class Ticker: SwiftCrossUI.ObservableObject {
    var onFrame: ((Swift.Duration) -> Void)?
    private var previous: ContinuousClock.Instant?
    #if os(Windows)
    private var token: EventCleanup?
    #else
    private var timer: Timer?
    #endif

    var isRunning = false {
        didSet {
            guard isRunning != oldValue else { return }
            previous = nil
            isRunning ? start() : stop()
        }
    }

    private func tick() {
        let now = ContinuousClock.now
        guard let last = previous else { return previous = now }
        // Em telas de 120 Hz ou mais, desenhar todos os quadros gastaria o dobro sem mudar o jogo.
        guard now - last > .milliseconds(12) else { return }
        previous = now
        Meter.shared?.count(now - last)
        onFrame?(now - last)
    }

    #if os(Windows)
    private func start() {
        token = CompositionTarget.rendering.addHandler { [weak self] _, _ in self?.tick() }
    }
    private func stop() {
        token?.dispose()
        token = nil
    }
    #else
    private func start() {
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
    private func stop() {
        timer?.invalidate()
        timer = nil
    }
    #endif
}
