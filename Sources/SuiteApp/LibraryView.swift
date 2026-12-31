import GameCatalog
import RoomCore
import SuiteCore
import SuiteUI
import SwiftUI

struct LibraryView: View {
    let store: SaveStore

    private enum Shelf: Hashable {
        case all
        case family(GameFamily)
    }

    @State private var shelf: Shelf? = .all
    /// Para testes, `--args -AbrirJogo xadrez` abre direto em um jogo.
    @State private var path = UserDefaults.standard.string(forKey: "AbrirJogo").map { [$0] } ?? []
    @State private var search = ""
    @State private var columns = NavigationSplitViewVisibility.all
    /// A janela é estreita para as estantes e um jogo lado a lado.
    @State private var isNarrow = false
    /// As estantes foram recolhidas pelo app, e não por quem joga.
    @State private var hasTucked = false
    /// Jogos com partida em andamento, do mais recente para o mais antigo.
    @State private var inProgress: [String] = []
    @State private var isJoining = false
    @State private var isConfirmingLeave = false
    private var room: RoomCenter { .shared }
    private var updates: UpdateCenter { .shared }
    /// O jogo da sala em que este Mac entrou, quando ela já começou.
    private var roomGame: String? {
        guard let info = room.guest?.info, info.isPlaying, room.guest?.table != nil else { return nil }
        return GameCatalog.game(info.game)?.id
    }

    private var families: [GameFamily] {
        GameFamily.allCases.filter { family in GameCatalog.games.contains { $0.info.family == family } }
    }

    private var shown: [AnyGameModule] {
        GameCatalog.games.filter { game in
            if case .family(let family) = shelf, game.info.family != family { return false }
            return search.isEmpty || game.info.title.localizedStandardContains(search)
        }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $shelf) {
                Label("Todos os jogos", systemImage: "square.grid.2x2").tag(Shelf.all)
                Section("Famílias") {
                    ForEach(families) { family in
                        Label(family.title, systemImage: family.symbol).tag(Shelf.family(family))
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 260)
        } detail: {
            NavigationStack(path: $path) {
                shelfView
                    .navigationDestination(for: String.self) { id in
                        if let game = GameCatalog.game(id) { game.makeScreen(store).id(id) }
                    }
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width < Self.roomyWidth } action: {
            isNarrow = $0
            tuck()
        }
        .onChange(of: path.isEmpty) { tuck() }
        .onChange(of: shelf) {
            // Trocar de estante no meio de uma sala derrubaria a partida dos outros.
            if room.isActive, !path.isEmpty { isConfirmingLeave = true } else { path = [] }
        }
        .confirmationDialog(room.host == nil ? "Sair da sala?" : "Encerrar a sala para todos?",
                            isPresented: $isConfirmingLeave) {
            Button(room.host == nil ? "Sair da sala" : "Encerrar sala", role: .destructive) { path = [] }
            Button("Continuar jogando", role: .cancel) {}
        }
        .sheet(isPresented: $isJoining) {
            JoinRoomView(title: { GameCatalog.game($0)?.info.title }) { isJoining = false }
                .interactiveDismissDisabled()
        }
        .onChange(of: roomGame) {
            guard let roomGame else {
                // Quem saiu da sala por conta própria volta à biblioteca; quem recebeu um aviso, depois dele.
                if room.guest == nil, !hasNotice { path = [] }
                return
            }
            isJoining = false
            path = [roomGame]
        }
        .alert("A sala acabou", isPresented: Binding { hasNotice } set: { if !$0 { closeNotice() } }) {
            Button("OK", action: closeNotice)
        } message: {
            Text(room.notice ?? "")
        }
        .sheet(isPresented: Binding { updates.isShowing } set: { updates.isShowing = $0 }) {
            UpdatePanel().interactiveDismissDisabled()
        }
        .onChange(of: canAnnounce, initial: true) { if canAnnounce { updates.announce() } }
        .task { await updates.watch() }
        .onChange(of: path) { refresh() }
        .onAppear(perform: refresh)
    }

    private nonisolated static let roomyWidth: CGFloat = 1000

    /// Na janela estreita, um jogo aberto fica com a largura toda; as estantes voltam com a biblioteca ou com a janela.
    private func tuck() {
        let wantsRoom = isNarrow && !path.isEmpty
        if wantsRoom, columns != .detailOnly { (columns, hasTucked) = (.detailOnly, true) }
        if !wantsRoom, hasTucked { (columns, hasTucked) = (.all, false) }
    }

    /// Enquanto se digita o código, o aviso aparece ali mesmo.
    private var hasNotice: Bool { !isJoining && room.notice?.isEmpty == false }

    /// Uma versão nova espera a pessoa voltar à biblioteca: nunca interrompe uma partida nem outro aviso.
    private var canAnnounce: Bool {
        updates.hasAnnouncement && path.isEmpty && !room.isActive && !isJoining && !hasNotice && !isConfirmingLeave
    }

    private func closeNotice() {
        room.notice = nil
        path = []
    }

    private func refresh() {
        // A tela que fecha grava em `onDisappear`; espera essa volta do ciclo antes de ler o disco.
        Task { inProgress = store.savedGames().filter { GameCatalog.game($0) != nil } }
    }

    private var shelfView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                // Só as mais recentes: com muitos jogos começados, o catálogo sumiria lá embaixo.
                let started = inProgress.compactMap(GameCatalog.game).filter { game in
                    shown.contains { $0.id == game.id }
                }.prefix(4)
                if !started.isEmpty { section("Continuar", Array(started)) }
                if !shown.isEmpty { section(title, shown) }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.backdrop)
        .overlay {
            if shown.isEmpty { ContentUnavailableView.search(text: search) }
        }
        .navigationTitle("Sossego")
        .searchable(text: $search, prompt: "Buscar jogo")
        .toolbar {
            ToolbarItem {
                Button("Entrar em uma sala", systemImage: "person.2") { isJoining = true }
                    .help("Jogar com outro Mac no mesmo Wi-Fi")
            }
        }
    }

    private var title: String {
        if case .family(let family) = shelf { return family.title }
        return "Todos os jogos"
    }

    private func section(_ title: String, _ games: [AnyGameModule]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 300), spacing: 18)],
                      alignment: .leading, spacing: 18) {
                ForEach(games) { game in GameTile(game: game) { path = [game.id] } }
            }
        }
    }
}

private struct GameTile: View {
    let game: AnyGameModule
    let open: () -> Void

    @State private var isHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                game.makeArtwork()
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1.5, contentMode: .fit)
                    .clipped()
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(game.info.title).font(.headline)
                    Text(game.info.tagline)
                        .font(.callout)
                        .foregroundStyle(Theme.quietInk)
                        .lineLimit(2, reservesSpace: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.cell)
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.primary.opacity(isHovering ? 0.22 : 0.08), lineWidth: 1)
            }
            .contentShape(.rect(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .shadow(color: .black.opacity(isHovering ? 0.14 : 0.05), radius: isHovering ? 12 : 4, y: isHovering ? 5 : 2)
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: isHovering)
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Abre o jogo")
    }
}
