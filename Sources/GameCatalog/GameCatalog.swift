import SuiteUI

/// Todos os jogos compilados no app. A lista vem do `CatalogPlugin`; não há registro manual.
@MainActor
public enum GameCatalog {
    public static let games: [AnyGameModule] = generated.sorted {
        $0.info.title.localizedStandardCompare($1.info.title) == .orderedAscending
    }

    public static func game(_ id: String) -> AnyGameModule? { games.first { $0.id == id } }
}
