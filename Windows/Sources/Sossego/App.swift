import DefaultBackend
import PortUI
import RoomCore
import SuiteCore
import SuiteUI

@main
struct SossegoApp: App {
    init() {
        #if os(macOS)
        Photo.scheduleIfAsked()
        #endif
    }

    var body: some Scene {
        WindowGroup("Sossego") { LibraryView(store: .standard).sendsKeys() }
            .defaultSize(width: 1080, height: 740)
    }
}

/// Todos os jogos, por família, e o jogo aberto.
private struct LibraryView: View {
    let store: SaveStore

    private static let games = catalog.sorted {
        $0.info.title.compare($1.info.title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedAscending
    }

    /// Para testes, a variável `SOSSEGO_JOGO` abre direto em um jogo.
    @State private var open = ProcessInfo.processInfo.environment["SOSSEGO_JOGO"].flatMap { $0.isEmpty ? nil : $0 }
    @State private var family: GameFamily?
    @State private var search = ""
    /// Jogos com partida em andamento, do mais recente para o mais antigo.
    @State private var inProgress: [String] = []
    @State private var isJoining = false
    private var room: RoomCenter { .shared }
    private var updates: UpdateCenter { .shared }

    /// O jogo da sala em que este computador entrou, quando ela já começou.
    private var roomGame: String? {
        guard let info = room.guest?.info, info.isPlaying, room.guest?.table != nil else { return nil }
        return game(info.game)?.id
    }

    private func game(_ id: String) -> AnyGameModule? { Self.games.first { $0.id == id } }

    private var shown: [AnyGameModule] {
        Self.games.filter { game in
            (family == nil || game.info.family == family)
                && (search.isEmpty
                    || game.info.title.range(of: search, options: [.caseInsensitive, .diacriticInsensitive]) != nil)
        }
    }

    var body: some View {
        // Lido só dentro do `Binding` da folha, o dado não seria observado, e o aviso pedido pelo botão não abriria.
        let _ = updates.isShowing
        content
            .whenChanged(of: roomGame) {
                guard let roomGame else {
                    // Quem saiu da sala por conta própria volta à biblioteca; quem recebeu um aviso, depois dele.
                    if room.guest == nil, !hasNotice { open = nil }
                    return
                }
                isJoining = false
                open = roomGame
            }
            .whenChanged(of: open) { refresh() }
            .whenChanged(of: canAnnounce, initial: true) { _, isTime in if isTime { updates.announce() } }
            .task { await updates.watch(version: appVersion) }
            .sheet(isPresented: Binding { updates.isShowing } set: { updates.isShowing = $0 }) {
                UpdatePanel().interactiveDismissDisabled().takesKeys()
            }
            .onAppear { refresh() }
            .sheet(isPresented: $isJoining) {
                JoinRoomView(title: { game($0)?.info.title }) { isJoining = false }
                    .interactiveDismissDisabled()
                    .takesKeys()
            }
            .alert("A sala acabou", isPresented: Binding { hasNotice } set: { if !$0 { closeNotice() } }) {
                Button("OK") { closeNotice() }
            } message: {
                Text(room.notice ?? "")
            }
    }

    @ViewBuilder private var content: some View {
        if let open, let game = game(open) {
            GameScreen(game, store: store).environment(\.leaveGame, { self.open = nil })
        } else {
            VStack(spacing: 0) {
                header
                ScrollView { shelves.padding(24) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.backdrop)
        }
    }

    /// Enquanto se digita o código, o aviso aparece ali mesmo.
    private var hasNotice: Bool { !isJoining && room.notice?.isEmpty == false }

    /// Uma versão nova espera a pessoa voltar à biblioteca: nunca interrompe uma partida nem outro aviso.
    private var canAnnounce: Bool { updates.hasAnnouncement && open == nil && !room.isActive && !isJoining && !hasNotice }

    private func closeNotice() {
        room.notice = nil
        open = nil
    }

    private func refresh() {
        // A tela que fecha grava em `onDisappear`; espera essa volta do ciclo antes de ler o disco.
        Task { inProgress = store.savedGames().filter { game($0) != nil } }
    }

    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Text("Sossego").font(.title2)
                Button("Buscar atualizações", systemImage: "arrow.triangle.2.circlepath") { updates.ask() }
                    .labelStyle(.iconOnly).help("Buscar atualizações")
                Spacer()
                SearchField("Buscar jogo", text: $search).frame(width: 220)
                Button("Entrar em uma sala", systemImage: "person.2") { isJoining = true }
            }
            HStack(spacing: 8) {
                shelf("Todos os jogos", nil)
                ForEach(GameFamily.allCases.filter { family in Self.games.contains { $0.info.family == family } }) {
                    shelf($0.title, $0)
                }
                Spacer()
            }
        }
        .padding(12)
        .background(Theme.cell)
    }

    @ViewBuilder private func shelf(_ title: String, _ value: GameFamily?) -> some View {
        if family == value {
            Button(title) {}.buttonStyle(.glassProminent)
        } else {
            Button(title) { family = value }
        }
    }

    private var shelves: some View {
        let games = shown
        // Só as mais recentes: com muitos jogos começados, o catálogo sumiria lá embaixo.
        let started = inProgress.compactMap { id in games.first { $0.id == id } }.prefix(4)
        return VStack(alignment: .leading, spacing: 28) {
            if !started.isEmpty { section("Continuar", Array(started)) }
            if games.isEmpty {
                Text("Nenhum jogo com “\(search)”.").foregroundStyle(Theme.quietInk)
            } else {
                section(family?.title ?? "Todos os jogos", games)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section(_ title: String, _ games: [AnyGameModule]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title3)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 280), spacing: 18)], alignment: .leading, spacing: 18) {
                ForEach(games) { game in GameTile(game: game).onTapGesture { open = game.id } }
            }
        }
    }
}

private struct GameTile: View {
    let game: AnyGameModule

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            game.makeArtwork().aspectRatio(1.5, contentMode: .fit)
            VStack(alignment: .leading, spacing: 3) {
                Text(game.info.title).font(.headline)
                Text(game.info.tagline).font(.callout).foregroundStyle(Theme.quietInk).lineLimit(2, reservesSpace: true)
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cell)
        .cornerRadius(14)
    }
}
