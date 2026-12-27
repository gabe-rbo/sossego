import DefaultBackend
import PortUI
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

    private static let games = catalog.sorted { $0.info.title.lowercased() < $1.info.title.lowercased() }

    /// Para testes, a variável `SOSSEGO_JOGO` abre direto em um jogo.
    @State private var open = ProcessInfo.processInfo.environment["SOSSEGO_JOGO"]
    @State private var family: GameFamily?

    var body: some View {
        if let game = Self.games.first(where: { $0.id == open }) {
            game.makeScreen(store).environment(\.leaveGame, { open = nil })
        } else {
            VStack(spacing: 0) {
                shelves
                ScrollView { tiles.padding(24) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.backdrop)
        }
    }

    private var shelves: some View {
        HStack(spacing: 8) {
            shelf("Todos os jogos", nil)
            ForEach(GameFamily.allCases.filter { family in Self.games.contains { $0.info.family == family } }) {
                shelf($0.title, $0)
            }
            Spacer()
        }
        .padding(12)
        .background(Theme.cell)
    }

    private func shelf(_ title: String, _ value: GameFamily?) -> some View {
        Button(title) { family = value }.disabled(family == value)
    }

    private var tiles: some View {
        GridOfTiles(games: Self.games.filter { family == nil || $0.info.family == family }) { open = $0 }
    }
}

private struct GridOfTiles: View {
    let games: [AnyGameModule]
    let open: (String) -> Void
    private let columns = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(stride(from: 0, to: games.count, by: columns)), id: \.self) { start in
                HStack(alignment: .top, spacing: 18) {
                    ForEach(Array(games[start..<min(start + columns, games.count)])) { game in
                        GameTile(game: game).onTapGesture { open(game.id) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GameTile: View {
    let game: AnyGameModule

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            game.makeArtwork().frame(width: 232, height: 155)
            VStack(alignment: .leading, spacing: 3) {
                Text(game.info.title).font(.headline)
                Text(game.info.tagline).font(.callout).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
            }
            .padding(14)
        }
        .frame(width: 232)
        .background(Theme.cell)
        .cornerRadius(14)
    }
}
