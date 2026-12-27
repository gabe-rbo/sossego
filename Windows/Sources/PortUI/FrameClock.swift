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
            .onChange(of: isRunning, initial: true) { ticker.isRunning = isRunning }
            .onDisappear { ticker.isRunning = false }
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
