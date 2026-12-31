import PortUI
import SuiteCore
import protocol SwiftCrossUI.ObservableObject
import class SwiftCrossUI.Published

/// O que dizer quando a partida acaba.
public struct GameResult: Equatable {
    public var title: String
    public var message: String
    public var symbol: String

    public init(_ title: String, _ message: String, symbol: String = "checkmark.seal.fill") {
        self.title = title
        self.message = message
        self.symbol = symbol
    }
}

/// A moldura de um jogo por jogadas. Tem a mesma forma da do Mac, para as telas dos jogos não mudarem; aqui a barra
/// de ferramentas é desenhada dentro da janela.
public struct GameScaffold<R: GameRules, Board: View, OptionsForm: View>: View {
    private let info: GameInfo
    private let session: GameSession<R>
    private let backdrop: Color
    private let caption: (R.State) -> String
    private let result: (R.State, GameOutcome) -> GameResult
    private let board: (R.State) -> Board
    private let optionsForm: (Binding<R.Options>) -> OptionsForm

    public init(
        _ info: GameInfo,
        session: GameSession<R>,
        backdrop: Color = Theme.backdrop,
        caption: @escaping (R.State) -> String,
        result: @escaping (R.State, GameOutcome) -> GameResult,
        @ViewBuilder board: @escaping (R.State) -> Board,
        @ViewBuilder optionsForm: @escaping (Binding<R.Options>) -> OptionsForm
    ) {
        self.info = info
        self.session = session
        self.backdrop = backdrop
        self.caption = caption
        self.result = result
        self.board = board
        self.optionsForm = optionsForm
    }

    public var body: some View {
        GameFrame(
            info: info, backdrop: backdrop, caption: session.state.map(caption) ?? "",
            isPreparing: session.isPreparing, failure: session.failure,
            result: session.state.flatMap { state in
                if case .finished(let outcome) = session.status { result(state, outcome) } else { nil }
            },
            options: session.options,
            undo: session.canUndo ? { session.undo() } : nil,
            redo: session.canRedo ? { session.redo() } : nil,
            stake: { session.stake },
            canRestart: session.canRestart,
            restart: { session.restart() },
            newGame: { session.newGame(options: $0) },
            canStartNew: !session.isGuest,
            optionsForm: optionsForm
        ) {
            // Em sala, quem manda dar outra partida é quem a abriu.
            VStack(spacing: 0) {
                if RoomStrip.isShown(isWaitingToGoOn: session.isWaitingToGoOn) {
                    RoomStrip(isWaitingToGoOn: session.isWaitingToGoOn).padding(.bottom, 12)
                }
                if let state = session.state { board(state) }
            }
        }
        // Voltar encerraria a sala sem aviso; sai-se dela pelo próprio painel.
        .environment(\.hidesBack, session.room != nil)
        .toolbar {
            if session.supportsRooms {
                ToolbarItem { RoomButton(session: session, optionsForm: optionsForm) }
            }
            ToolbarItemGroup {
                Button("Desfazer", systemImage: "arrow.uturn.backward") { session.undo() }
                    .disabled(!session.canUndo)
                    .help("Desfazer (Ctrl+Z)")
                Button("Refazer", systemImage: "arrow.uturn.forward") { session.redo() }
                    .disabled(!session.canRedo)
                    .help("Refazer (Ctrl+Shift+Z)")
            }
        }
        .onAppear { session.open() }
        .onDisappear { session.close() }
        .onQuit { session.flush() }
    }
}

extension GameScaffold where OptionsForm == EmptyView {
    /// Para jogos sem opções.
    public init(
        _ info: GameInfo,
        session: GameSession<R>,
        backdrop: Color = Theme.backdrop,
        caption: @escaping (R.State) -> String,
        result: @escaping (R.State, GameOutcome) -> GameResult,
        @ViewBuilder board: @escaping (R.State) -> Board
    ) {
        self.init(info, session: session, backdrop: backdrop, caption: caption, result: result,
                  board: board, optionsForm: Self.noOptions)
    }

    private static func noOptions(_ options: Binding<R.Options>) -> EmptyView { EmptyView() }
}

/// O que as molduras de jogos por jogadas e em tempo real têm em comum.
struct GameFrame<Options, OptionsForm: View, Content: View>: View {
    let info: GameInfo
    let backdrop: Color
    let caption: String
    let isPreparing: Bool
    let failure: String?
    let result: GameResult?
    let options: Options
    let undo: (() -> Void)?
    let redo: (() -> Void)?
    let stake: () -> Stake
    let canRestart: Bool
    let restart: () -> Void
    let newGame: (Options) -> Void
    var canStartNew = true
    let optionsForm: (Binding<Options>) -> OptionsForm
    /// Chamado quando um painel abre, para um jogo em tempo real se pausar.
    var willInterrupt: () -> Void = {}
    @ViewBuilder let content: Content

    @State private var draft: Options?
    @State private var isShowingHelp = false
    @State private var isShowingTutorial = false
    @Environment(\.tutorial) private var tutorial
    @State private var isResultHidden = false
    @State private var discard: Discard?
    @Environment(\.leaveGame) private var leave
    @Environment(\.hidesBack) private var hidesBack
    @Environment(\.toolbarItems) private var items

    var body: some View {
        // Publicar aqui, e não em um aviso de mudança, mantém a barra em dia com tudo o que esta tela lê.
        let _ = GameBarHost.shared.show(AnyView(bar))
        VStack(spacing: 0) {
            ZStack {
                content
                    .padding(20)
                    .disabled(isPreparing)
                    .opacity(isPreparing ? 0.35 : 1)
                if isPreparing { PreparingLabel() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            banner
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(backdrop)
        .onDisappear { GameBarHost.shared.show(nil) }
        .whenChanged(of: result) { isResultHidden = false }
        .sheet(isPresented: $isShowingHelp) {
            HelpView(info: info, tutorial: tutorialFromHelp) { isShowingHelp = false }.takesKeys()
        }
        .sheet(isPresented: $isShowingTutorial) {
            TutorialView(game: info.title, pages: tutorial) { isShowingTutorial = false }.takesKeys()
        }
        .onAppear { welcome() }
        // Uma partida em tempo real que fica pronta por trás do tutorial espera por ele.
        .whenChanged(of: isPreparing) { if isShowingTutorial { willInterrupt() } }
        .sheet(isPresented: Binding { draft != nil } set: { if !$0 { draft = nil } }) { newGameForm.takesKeys() }
        .confirming($discard)
        .onKeyPress(phases: .down, action: shortcut)
    }

    private var bar: some View {
        GameBar(title: info.title, caption: caption, back: hidesBack ? nil : leave, items: items) {
            Button("Como jogar", systemImage: "questionmark", action: showHelp).help("Como jogar (F1)")
            Button("Novo jogo", systemImage: "plus", action: chooseNewGame)
                .disabled(!canStartNew)
                .help("Novo jogo (Ctrl+N)")
        }
    }

    private func shortcut(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.contains(.command), draft == nil, !isShowingHelp, !isShowingTutorial, discard == nil else { return .ignored }
        switch (press.key.character, press.modifiers.contains(.shift)) {
        case ("n", false): chooseNewGame()
        case ("r", false): if canRestart { askToRestart() }
        case ("z", false): undo?()
        case ("z", true), ("y", false): redo?()
        default: return .ignored
        }
        return .handled
    }

    private func askToRestart() {
        guard stake() >= .some else { return restart() }
        willInterrupt()
        discard = Discard(title: "Recomeçar esta partida?", action: "Recomeçar", run: restart)
    }

    private func askToStart(_ chosen: Options) {
        guard stake() >= .high else { return newGame(chosen) }
        discard = Discard(title: "Começar outra partida?", action: "Começar outra") { newGame(chosen) }
    }

    private func chooseNewGame() {
        guard canStartNew else { return }
        willInterrupt()
        draft = options
    }

    private func showHelp() {
        willInterrupt()
        isShowingHelp = true
    }

    private var tutorialFromHelp: (() -> Void)? {
        guard !tutorial.isEmpty else { return nil }
        return {
            isShowingHelp = false
            // Uma folha só abre depois de a outra fechar.
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                showTutorial()
            }
        }
    }

    /// Na primeira visita a um jogo com tutorial, ele se abre sozinho.
    private func welcome() {
        guard !tutorial.isEmpty, !RoomCenter.shared.isActive, TutorialMemory.opensAlone(info.id) else { return }
        showTutorial()
    }

    private func showTutorial() {
        willInterrupt()
        TutorialMemory.markSeen(info.id)
        isShowingTutorial = true
    }

    private var newGameForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Novo jogo").font(.title2)
            if OptionsForm.self != EmptyView.self {
                ScrollView { Form { optionsForm(Binding { draft ?? options } set: { draft = $0 }) } }
                    .frame(maxHeight: 460)
            }
            HStack(spacing: 8) {
                Button("Recomeçar este") {
                    draft = nil
                    askToRestart()
                }
                .disabled(!canRestart)
                Spacer(minLength: 24)
                Button("Cancelar") { draft = nil }
                Button("Começar") {
                    let chosen = draft ?? options
                    draft = nil
                    askToStart(chosen)
                }
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    // MARK: Avisos

    @ViewBuilder private var banner: some View {
        if let failure {
            BannerView(result: GameResult("Algo deu errado", failure, symbol: "exclamationmark.triangle.fill")) {
                Button("Novo jogo", action: chooseNewGame)
            }
        } else if let result, !isResultHidden, !isPreparing {
            BannerView(result: result) {
                Button("Ver o tabuleiro") { isResultHidden = true }
                if canStartNew { Button("Jogar de novo") { newGame(options) } }
            }
        }
    }
}

extension EnvironmentValues {
    @Entry var hidesBack = false
}

/// A barra fica fora da tela do jogo, como no Mac: o que um jogo põe por cima dele todo, como uma campanha, não a cobre.
///
/// Não pode ser `@Observable`: o SwiftCrossUI passaria a mudança também às telas de fora, que refazem o jogo, que
/// publica a barra de novo, sem fim. Assim só `ShownBar` fica sabendo.
@MainActor final class GameBarHost: SwiftCrossUI.ObservableObject {
    static let shared = GameBarHost()
    @SwiftCrossUI.Published private(set) var bar: AnyView?
    func show(_ bar: AnyView?) { self.bar = bar }
}

/// O jogo aberto, com a barra dele em cima.
public struct GameScreen: View {
    private let game: AnyGameModule
    private let store: SaveStore
    public init(_ game: AnyGameModule, store: SaveStore) { (self.game, self.store) = (game, store) }

    public var body: some View {
        VStack(spacing: 0) {
            // Tamanho fixo: a barra muda com o jogo, e uma mudança de tamanho dela refaria o jogo, que a publicaria de novo.
            ShownBar().frame(maxWidth: .infinity).frame(height: 54)
            game.makeScreen(store)
        }
    }
}

private struct ShownBar: View {
    @State private var host = GameBarHost.shared
    var body: some View { if let bar = host.bar { bar.frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.cell) } }
}

/// O nome do jogo, a situação da partida e os botões. Os que vêm de fora da moldura ficam antes.
private struct GameBar<Own: View>: View {
    let title: String
    let caption: String
    let back: (() -> Void)?
    let items: [AnyView]
    @ViewBuilder let own: Own

    var body: some View {
        HStack(spacing: 8) {
            if let back { Button("Voltar", systemImage: "chevron.left", action: back).help("Voltar aos jogos") }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.headline)
                Text(caption).font(.callout).foregroundStyle(Theme.quietInk).lineLimit(1)
            }
            Spacer(minLength: 12)
            ForEach(Array(items.enumerated()), id: \.offset) { $0.element }
            own
        }
        .labelStyle(.iconOnly)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.cell)
    }
}

/// Aparece só se a preparação demorar, para não piscar.
private struct PreparingLabel: View {
    @State private var isVisible = false

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Preparando o jogo")
        }
        .padding(16)
        .opacity(isVisible ? 1 : 0)
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            isVisible = true
        }
    }
}

private struct BannerView<Actions: View>: View {
    let result: GameResult
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(spacing: 16) {
            Text(Image(systemName: result.symbol)).font(.title).foregroundStyle(Theme.selection)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title).font(.headline)
                Text(result.message).font(.callout).foregroundStyle(Theme.quietInk)
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) { actions }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Theme.cell)
    }
}

private struct HelpView: View {
    let info: GameInfo
    let tutorial: (() -> Void)?
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(info.title).font(.title2)
                Spacer(minLength: 12)
                if let tutorial { Button("Ver o tutorial", action: tutorial).buttonStyle(.glassProminent) }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    section("Regras", info.rules)
                    section("Controles", info.controls)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 460)
            HStack {
                Spacer()
                Button("Fechar") { close() }
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private func section(_ title: String, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Text("•").foregroundStyle(Theme.quietInk)
                    // O destaque do Markdown sai; as palavras ficam.
                    Text(item.replacingOccurrences(of: "**", with: ""))
                }
            }
        }
    }
}
