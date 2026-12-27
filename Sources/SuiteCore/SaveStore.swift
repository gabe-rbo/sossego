import Foundation

/// Arquivos das partidas em andamento, um por jogo.
public struct SaveStore: Sendable {
    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    /// `~/Library/Application Support/Sossego/Partidas`
    public static let standard = SaveStore(
        directory: URL.applicationSupportDirectory.appending(path: "Sossego/Partidas", directoryHint: .isDirectory))

    /// Últimas opções escolhidas em cada jogo.
    public var preferences: SaveStore {
        SaveStore(directory: directory.appending(path: "Opções", directoryHint: .isDirectory))
    }

    public func url(for game: String) -> URL { directory.appending(path: "\(game).json") }

    public func read(_ game: String) -> Data? { try? Data(contentsOf: url(for: game)) }

    public func write(_ data: Data, for game: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url(for: game), options: .atomic)
    }

    public func remove(_ game: String) { try? FileManager.default.removeItem(at: url(for: game)) }

    /// Identificadores dos jogos com partida salva, da mais recente para a mais antiga.
    public func savedGames() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files
            .filter { $0.pathExtension == "json" }
            .map { url in
                let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                return (url.deletingPathExtension().lastPathComponent, date ?? .distantPast)
            }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }
}

// MARK: Opções

extension SaveStore {
    private struct SavedOptions<Options: Codable>: Codable {
        var rulesVersion: Int
        var options: Options
    }

    /// As últimas opções usadas em um jogo, para começar o próximo do mesmo jeito.
    public func savedOptions<Options: Codable>(for game: String, rulesVersion: Int) -> Options? {
        guard let data = preferences.read(game),
              let saved = try? JSONDecoder().decode(SavedOptions<Options>.self, from: data),
              saved.rulesVersion == rulesVersion
        else { return nil }
        return saved.options
    }

    public func saveOptions<Options: Codable>(_ options: Options?, for game: String, rulesVersion: Int) {
        guard let options else { return preferences.remove(game) }
        guard let data = try? JSONEncoder().encode(SavedOptions(rulesVersion: rulesVersion, options: options))
        else { return }
        try? preferences.write(data, for: game)
    }
}
