import SuiteCore
import PortUI
import protocol SwiftCrossUI.ObservableObject
import class SwiftCrossUI.Published

/// Muda a cada quadro. Não é `@Observable` porque o SwiftCrossUI refaria também todas as telas de fora.
@MainActor final class FrameSignal: SwiftCrossUI.ObservableObject {
    @SwiftCrossUI.Published var count = 0
}

/// A moldura de um jogo em tempo real. Igual à `GameScaffold`, com pausa e velocidade no lugar de desfazer.
///
/// O relógio acompanha a tela e para sozinho quando a janela perde o foco, some ou quando um menu abre.
/// O jogo volta só quando o jogador pede.
///
/// A cada quadro só o tabuleiro é refeito. Este `body` não pode ler `session.run` durante a partida: a
/// barra de ferramentas inteira seria montada de novo 60 vezes por segundo.
public struct RealtimeScaffold<R: RealtimeRules, Board: View, OptionsForm: View>: View {
    private let info: GameInfo
    private let session: RealtimeSession<R>
    private let backdrop: Color
    private let speeds: [Int]
    private let caption: (R.State) -> String
    private let result: (R.State, GameOutcome) -> GameResult
    private let board: (R.State, Double) -> Board
    private let optionsForm: (Binding<R.Options>) -> OptionsForm

    @State private var subtitle = ""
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
            info: info, backdrop: backdrop, caption: session.isPaused && R.acceptsInputWhilePaused ? "Em pausa · \(subtitle)" : subtitle,
            isPreparing: session.isPreparing, failure: session.failure,
            result: finalResult,
            options: session.options, undo: nil, redo: nil,
            stake: { session.stake },
            canRestart: session.hasRun,
            restart: { session.restart() },
            newGame: { session.newGame(options: $0) },
            optionsForm: optionsForm,
            willInterrupt: { session.pause() }
        ) {
            ZStack {
                Live(session, content: board)
                // Se dá para jogar em pausa, o botão cobriria o campo: aí o da barra ganha o nome por extenso.
                if session.isPaused, !session.isPreparing, !R.acceptsInputWhilePaused {
                    Button("Continuar", systemImage: "play.fill") { session.resume() }
                        .buttonStyle(.glassProminent)
                        .controlSize(.extraLarge)
                }
            }
            .background { FrameClock(isRunning: session.isRunning) { session.advance(by: $0) } }
            .background { LiveCaption(session: session, caption: caption, text: $subtitle) }
        }
        .toolbar {
            ToolbarItemGroup {
                if speeds.count > 1 {
                    // Curto: na menor janela, com "Continuar" por extenso, o que sobra iria para o menu "»".
                    Button("\(session.speed)×") {
                        let index = speeds.firstIndex(of: session.speed) ?? 0
                        session.speed = speeds[(index + 1) % speeds.count]
                    }
                    .help("Mudar a velocidade")
                    .accessibilityLabel("Velocidade \(session.speed)×")
                }
                if session.isPaused, R.acceptsInputWhilePaused {
                    pauseButton.labelStyle(.titleAndIcon)
                } else {
                    pauseButton
                }
            }
        }
        .onAppear { session.open() }
        .onDisappear { session.close() }
        .whenChanged(of: appearsActive) { if !appearsActive, !runsInBackground { session.pause() } }
        // Uma partida que fica pronta depois que o jogador saiu do app espera por ele.
        .whenChanged(of: session.isRunning) {
            if session.isRunning, !NSApp.isActive, !runsInBackground { session.pause() }
        }
        .onQuit { session.save() }
    }

    private var pauseButton: some View {
        Button(session.isPaused ? "Continuar" : "Pausar",
               systemImage: session.isPaused ? "play.fill" : "pause.fill") {
            session.isPaused ? session.resume() : session.pause()
        }
        .keyboardShortcut("p", modifiers: [])
        .disabled(!session.hasRun || session.status.isFinished)
        .help(session.isPaused ? "Continuar (P)" : "Pausar (P)")
    }

    /// Lê a posição só depois do fim, quando ela já não muda.
    private var finalResult: GameResult? {
        guard case .finished(let outcome) = session.status, let run = session.run else { return nil }
        return result(run.state, outcome)
    }
}

/// Só para medir desempenho sem tomar a frente da tela: `--args -RodarEmSegundoPlano YES`.
private var runsInBackground: Bool { UserDefaults.standard.bool(forKey: "RodarEmSegundoPlano") }

/// Uma parte da tela que acompanha a partida, refeita a cada quadro.
///
/// O tabuleiro de um jogo pode receber só a sessão e pôr um `Live` em volta de cada parte que muda: o desenho em
/// um, o placar em outro. Assim mouse, teclado e foco, que ficam de fora, não são refeitos 60 vezes por segundo.
/// O que muda pouco deve ser uma view `Equatable`, com `.equatable()`.
public struct Live<R: RealtimeRules, Content: View>: View {
    private let session: RealtimeSession<R>
    private let content: (R.State, Double) -> Content
    @State private var frames: FrameSignal

    public init(
        _ session: RealtimeSession<R>, @ViewBuilder content: @escaping (R.State, Double) -> Content
    ) {
        self.session = session
        self.content = content
        _frames = State(initialValue: session.frames)
    }

    public var body: some View {
        let _ = frames.count
        if let run = session.run { content(run.state, run.progress) }
    }
}

/// Acompanha a posição e avisa a janela só quando o texto do subtítulo muda.
private struct LiveCaption<R: RealtimeRules>: View {
    let session: RealtimeSession<R>
    let caption: (R.State) -> String
    @Binding var text: String
    @State private var frames: FrameSignal

    init(session: RealtimeSession<R>, caption: @escaping (R.State) -> String, text: Binding<String>) {
        (self.session, self.caption, _text) = (session, caption, text)
        _frames = State(initialValue: session.frames)
    }

    var body: some View {
        let _ = frames.count
        let current = session.run.map { caption($0.state) } ?? ""
        Color.clear.whenChanged(of: current, initial: true) { text = current }
    }
}

