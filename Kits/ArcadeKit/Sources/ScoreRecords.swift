import Foundation
import SuiteCore

/// Recordes de pontos, um por jogo e por modo. Ficam junto das opções guardadas.
public struct ScoreRecords: Sendable {
    private let store: SaveStore
    private let file: String

    public init(game: String, store: SaveStore) {
        self.store = store.preferences
        file = "\(game)-recordes"
    }

    private var all: [String: Int] {
        store.read(file).flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) } ?? [:]
    }

    /// O melhor resultado do modo, ou zero se ainda não houve partida.
    public func best(_ mode: String) -> Int { all[mode] ?? 0 }

    /// Guarda os pontos se forem o novo recorde do modo.
    public func submit(_ score: Int, mode: String) {
        var records = all
        guard score > records[mode] ?? 0 else { return }
        records[mode] = score
        if let data = try? JSONEncoder().encode(records) { try? store.write(data, for: file) }
    }
}
