import AppKit
import SuiteCore
import SwiftUI

/// A moldura de um jogo em tempo real. Igual à `GameScaffold`, com pausa e velocidade no lugar de desfazer.
///
/// O relógio acompanha a tela e para sozinho quando a janela perde o foco, some ou quando um menu abre.
/// O jogo volta só quando o jogador pede.
public struct RealtimeScaffold<R: RealtimeRules, Board: View, OptionsForm: View>: View {
    private let info: GameInfo
    private let session: RealtimeSession<R>
    private let backdrop: Color
    private let speeds: [Int]
    private let caption: (R.State) -> String
    private let result: (R.State, GameOutcome) -> GameResult
    private let board: (R.State, Double) -> Board
    private let optionsForm: (Binding<R.Options>) -> OptionsForm

    @Environment(\.appearsActive) private var appearsActive

    /// - Parameters:
    ///   - speeds: velocidades oferecidas, como `[1, 2, 3]`.
    ///   - board: recebe a posição e a fração do próximo passo, de 0 a 1, para suavizar o movimento.
    ///     Desenhe em um `Canvas`; esta view é refeita a cada quadro.
    public init(
        _ info: GameInfo,
        session: RealtimeSession<R>,
        backdrop: Color = Theme.backdrop,
        speeds: [Int] = [1],
        caption: @escaping (R.State) -> String,
        result: @escaping (R.State, GameOutcome) -> GameResult,
        @ViewBuilder board: @escaping (R.State, Double) -> Board,
        @ViewBuilder optionsForm: @escaping (Binding<R.Options>) -> OptionsForm
    ) {
        self.info = info
        self.session = session
        self.backdrop = backdrop
        self.speeds = speeds
        self.caption = caption
        self.result = result
        self.board = board
        self.optionsForm = optionsForm
    }

    public var body: some View {
        GameFrame(
            info: info, backdrop: backdrop, caption: session.run.map { caption($0.state) } ?? "",
            isPreparing: session.isPreparing, failure: session.failure,
            result: session.run.flatMap { run in
                if case .finished(let outcome) = run.status { result(run.state, outcome) } else { nil }
            },
            options: session.options, undo: nil, redo: nil,
            canRestart: session.run != nil,
            restart: { session.restart() },
            newGame: { session.newGame(options: $0) },
            optionsForm: optionsForm,
            willInterrupt: { session.pause() }
        ) {
            ZStack {
                if let run = session.run { board(run.state, run.progress) }
                if session.isPaused, !session.isPreparing {
                    Button("Continuar", systemImage: "play.fill") { session.resume() }
                        .buttonStyle(.glassProminent)
                        .controlSize(.extraLarge)
                }
            }
            .background { FrameClock(isRunning: session.isRunning) { session.advance(by: $0) } }
        }
        .toolbar {
            ToolbarItemGroup {
                if speeds.count > 1 {
                    Button("Velocidade \(session.speed)×") {
                        let index = speeds.firstIndex(of: session.speed) ?? 0
                        session.speed = speeds[(index + 1) % speeds.count]
                    }
                    .help("Mudar a velocidade")
                }
                Button(session.isPaused ? "Continuar" : "Pausar",
                       systemImage: session.isPaused ? "play.fill" : "pause.fill") {
                    session.isPaused ? session.resume() : session.pause()
                }
                .keyboardShortcut("p", modifiers: [])
                .disabled(session.run == nil || session.status.isFinished)
                .help(session.isPaused ? "Continuar (P)" : "Pausar (P)")
            }
        }
        .onAppear { session.open() }
        .onDisappear { session.close() }
        .onChange(of: appearsActive) { if !appearsActive { session.pause() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            session.save()
        }
    }
}

/// Relógio sincronizado com a tela em que a janela está. Parado, não gasta nada.
private struct FrameClock: NSViewRepresentable {
    let isRunning: Bool
    let onFrame: (Duration) -> Void

    func makeNSView(context: Context) -> ClockView { ClockView() }

    func updateNSView(_ view: ClockView, context: Context) {
        view.onFrame = onFrame
        view.isRunning = isRunning
    }

    static func dismantleNSView(_ view: ClockView, coordinator: ()) { view.isRunning = false }

    final class ClockView: NSView {
        var onFrame: ((Duration) -> Void)?
        private var link: CADisplayLink?
        private var previous: CFTimeInterval?

        var isRunning = false {
            didSet {
                guard isRunning != oldValue else { return }
                link?.invalidate()
                link = nil
                previous = nil
                guard isRunning else { return }
                link = displayLink(target: self, selector: #selector(frameArrived))
                link?.add(to: .main, forMode: .common)
            }
        }

        @objc private func frameArrived(_ link: CADisplayLink) {
            defer { previous = link.timestamp }
            if let previous { onFrame?(.seconds(link.timestamp - previous)) }
        }
    }
}
