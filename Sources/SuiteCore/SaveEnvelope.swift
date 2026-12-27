import Foundation

/// O que envolve todo arquivo salvo: de que jogo é e com que versão das regras foi feito.
enum SaveEnvelope {
    private static let format = 1

    private struct Header: Codable {
        var format: Int
        var game: String
        var rulesVersion: Int
    }

    private struct Envelope<Content: Codable>: Codable {
        var format: Int
        var game: String
        var rulesVersion: Int
        var content: Content
    }

    static func encode<Content: Codable>(_ content: Content, game: String, rulesVersion: Int) throws -> Data {
        try JSONEncoder().encode(
            Envelope(format: format, game: game, rulesVersion: rulesVersion, content: content))
    }

    static func decode<Content: Codable>(
        _ type: Content.Type, from data: Data, game: String, rulesVersion: Int
    ) throws -> Content {
        // O cabeçalho vem primeiro porque o resto pode nem decodificar em outra versão.
        let header = try JSONDecoder().decode(Header.self, from: data)
        guard header.format == format, header.game == game, header.rulesVersion == rulesVersion else {
            throw SaveDecodingError.incompatible
        }
        return try JSONDecoder().decode(Envelope<Content>.self, from: data).content
    }
}

public enum SaveDecodingError: Error, Equatable {
    case incompatible
    case illegalHistory
}
