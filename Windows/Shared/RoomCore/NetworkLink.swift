import Foundation

// As salas ainda não funcionam entre sistemas: falta a conexão que o Mac e o Windows entendam os dois.

@MainActor
final class NetworkLink: RoomLink {
    var onMessage: ((Data) -> Void)?
    var onClose: (() -> Void)?
    func send(_ message: Data) {}
    func close() {}
}

@MainActor
final class RoomListener {
    enum Failure: Error { case unavailable }
    var onLink: ((NetworkLink) -> Void)?
    var onFailure: ((String) -> Void)?
    var onAnnounced: (() -> Void)?
    let isAnnounced = false
    func waitUntilAnnounced() async -> Bool { false }
    init(key: Data, salt: Data) throws { throw Failure.unavailable }
    func stop() {}
}

@MainActor
enum RoomFinder {
    enum Failure: Error, Equatable {
        case notFound, otherVersion
        case network(String)
    }

    static func connect(code: RoomCode, timeout: Duration = .seconds(12)) async throws -> NetworkLink {
        throw Failure.network("As salas ainda não funcionam no Windows.")
    }
}
