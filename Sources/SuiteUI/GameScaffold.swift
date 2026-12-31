import AppKit
import SuiteCore
import SwiftUI

/// Comandos do jogo aberto, para a barra de menus.
public struct GameCommands {
    public var newGame: () -> Void
    public var restart: (() -> Void)?
    public var undo: (() -> Void)?
    public var redo: (() -> Void)?
    public var help: () -> Void
    public var tutorial: (() -> Void)?
}

extension FocusedValues {
    @Entry public var gameCommands: GameCommands?
}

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

/// A moldura de um jogo por jogadas: barra de ferramentas, menus, novo jogo, desfazer, ajuda, espera e
/// resultado.
///
/// O jogo fornece só o tabuleiro, o formulário de opções e os textos. Botões próprios entram com
/// `.toolbar` por fora desta view.
public struct GameScaffold<R: GameRules, Board: View, OptionsForm: View>: View {
    private let info: GameInfo
    private let session: GameSession<R>
    private let backdrop: Color
    private let caption: (R.State) -> String
    private let result: (R.State, GameOutcome) -> GameResult
    private let board: (R.State) -> Board
    private let optionsForm: (Binding<R.Options>) -> OptionsForm

    /// - Parameters:
    ///   - caption: subtítulo da janela, como "Sua vez" ou "Difícil, 10 por 10".
    ///   - optionsForm: linhas de `Form` ligadas às opções.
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
            // Em sala, quem manda dar outra partida é quem a abriu.
            canStartNew: !session.isGuest,
            optionsForm: optionsForm
        ) {
            if let state = session.state {
                // Cartas que saem pela borda de cima da mesa não aparecem atrás do aviso da sala.
                board(state).clipShape(BelowNotice(isOn: session.supportsRooms && RoomStrip.isShown(isWaitingToGoOn: session.isWaitingToGoOn)))
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { RoomStrip(isWaitingToGoOn: session.isWaitingToGoOn) }
        // A seta de voltar encerraria a sala sem aviso.
        .navigationBarBackButtonHidden(session.room != nil)
        .toolbar {
            if session.supportsRooms {
                ToolbarItem { RoomButton(session: session, optionsForm: optionsForm) }
            }
            ToolbarItemGroup {
                Button("Desfazer", systemImage: "arrow.uturn.backward") { session.undo() }
                    .disabled(!session.canUndo)
                    .help("Desfazer (⌘Z)")
                Button("Refazer", systemImage: "arrow.uturn.forward") { session.redo() }
                    .disabled(!session.canRedo)
                    .help("Refazer (⇧⌘Z)")
            }
        }
        .onAppear { session.open() }
        .onDisappear { session.close() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            session.flush()
        }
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
                  board: board, optionsForm: { _ in EmptyView() })
    }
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
    /// Chamado quando um popover abre, para um jogo em tempo real se pausar.
    var willInterrupt: () -> Void = {}
    @ViewBuilder let content: Content

    @State private var draft: Options?
    @State private var isShowingHelp = false
    @State private var isShowingTutorial = false
    /// O tutorial foi pedido na ajuda, e espera o balão dela fechar.
    @State private var wantsTutorial = false
    @Environment(\.tutorial) private var tutorial
    @State private var isResultHidden = false
    @State private var discard: Discard?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            backdrop.ignoresSafeArea()
            content
                .buttonStyle(.legible)
                .padding(20)
                .disabled(isPreparing)
                .opacity(isPreparing ? 0.35 : 1)
            if isPreparing { PreparingLabel() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Empurra o tabuleiro em vez de cobri-lo.
        .safeAreaInset(edge: .bottom, spacing: 0) { banner }
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: result)
        .navigationTitle(info.title)
        .navigationSubtitle(caption)
        .toolbar { toolbar }
        .focusedSceneValue(\.gameCommands, GameCommands(
            newGame: chooseNewGame, restart: canRestart ? { askToRestart() } : nil, undo: undo, redo: redo, help: showHelp,
            tutorial: openTutorial))
        .onChange(of: result) { isResultHidden = false }
        .confirming($discard)
        .sheet(isPresented: $isShowingTutorial) {
            TutorialView(game: info.title, pages: tutorial) { isShowingTutorial = false }
        }
        .onAppear(perform: welcome)
        // Aqui, e não no balão: ele some sem avisar.
        .onChange(of: isShowingHelp) {
            guard !isShowingHelp, wantsTutorial else { return }
            wantsTutorial = false
            showTutorial()
        }
        // Uma partida em tempo real que fica pronta por trás do tutorial espera por ele.
        .onChange(of: isPreparing) { if isShowingTutorial { willInterrupt() } }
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

    private var helpPanel: some View {
        HelpView(info: info, tutorial: tutorialFromHelp)
    }

    // Só quando o jogo tem tutorial.
    private var openTutorial: (() -> Void)? {
        guard !tutorial.isEmpty else { return nil }
        return { showTutorial() }
    }

    private var tutorialFromHelp: (() -> Void)? {
        guard !tutorial.isEmpty else { return nil }
        return {
            wantsTutorial = true
            isShowingHelp = false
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

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem {
            Button("Como jogar", systemImage: "questionmark", action: showHelp)
                .help("Como jogar")
                .popover(isPresented: $isShowingHelp, arrowEdge: .bottom) { helpPanel }
        }
        ToolbarSpacer(.fixed)
        ToolbarItem {
            Button("Novo jogo", systemImage: "plus", action: chooseNewGame)
                .disabled(!canStartNew)
                .help("Novo jogo (⌘N)")
                .popover(isPresented: Binding { draft != nil } set: { if !$0 { draft = nil } }, arrowEdge: .bottom) {
                    newGameForm
                }
        }
    }

    private var newGameForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Novo jogo").font(.headline)
            if OptionsForm.self != EmptyView.self {
                // Jogos com muitas regras personalizáveis rolam em vez de estourar a tela. A altura é sempre a
                // do conteúdo, até o limite, para a janela crescer junto quando aparecem mais opções.
                ScrollView { form }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(maxHeight: 460)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Recomeçar este") {
                    draft = nil
                    askToRestart()
                }
                .disabled(!canRestart)
                Spacer(minLength: 24)
                Button("Começar") {
                    let chosen = draft ?? options
                    draft = nil
                    askToStart(chosen)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .buttonStyle(.legible)
        .padding(16)
        .frame(minWidth: 290)
    }

    private var form: some View {
        Form { optionsForm(Binding { draft ?? options } set: { draft = $0 }) }.formStyle(.columns)
    }

    // MARK: Avisos

    @ViewBuilder private var banner: some View {
        if let failure {
            BannerView(result: GameResult("Algo deu errado", failure, symbol: "exclamationmark.triangle.fill")) {
                Button("Novo jogo", action: chooseNewGame).buttonStyle(.glassProminent)
            }
        } else if let result, !isResultHidden, !isPreparing {
            BannerView(result: result) {
                Button("Ver o tabuleiro") { withAnimation { isResultHidden = true } }.buttonStyle(.glass)
                if canStartNew {
                    Button("Jogar de novo") { newGame(options) }
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// Aparece só se a preparação demorar, para não piscar.
private struct PreparingLabel: View {
    @State private var isVisible = false

    var body: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text("Preparando o jogo")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassEffect()
        .opacity(isVisible ? 1 : 0)
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation { isVisible = true }
        }
    }
}

private struct BannerView<Actions: View>: View {
    let result: GameResult
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: result.symbol)
                .font(.title)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title).font(.headline)
                Text(result.message).font(.callout).foregroundStyle(Theme.quietInk)
            }
            // Na janela pequena quem quebra em linhas é a mensagem, não o nome dos botões.
            HStack(spacing: 8) { actions }.controlSize(.large).fixedSize()
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .padding(.vertical, 14)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 12)
        .padding(.bottom, 20)
        .accessibilityElement(children: .contain)
    }
}

/// Tudo ou, com o aviso à mostra, só o que está abaixo do alto da mesa.
private struct BelowNotice: Shape {
    let isOn: Bool

    func path(in rect: CGRect) -> Path {
        let far: CGFloat = 4000, top = isOn ? rect.minY : rect.minY - far
        return Path(CGRect(x: rect.minX - far, y: top, width: rect.width + 2 * far, height: rect.maxY + far - top))
    }
}

private struct HelpView: View {
    let info: GameInfo
    let tutorial: (() -> Void)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(info.title).font(.title2.weight(.semibold))
                    Spacer(minLength: 12)
                    if let tutorial { Button("Ver o tutorial", systemImage: "play.fill", action: tutorial).buttonStyle(.glassProminent) }
                }
                section("Regras", info.rules)
                section("Controles", info.controls)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fadesCutLines()
        .frame(width: 360)
        .frame(maxHeight: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func section(_ title: String, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").foregroundStyle(Theme.quietInk).accessibilityHidden(true)
                    Text((try? AttributedString(markdown: item)) ?? AttributedString(item))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
