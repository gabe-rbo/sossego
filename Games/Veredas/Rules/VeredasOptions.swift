import SuiteCore

public struct VeredasOptions: Codable, Hashable, Sendable {
    public enum Length: String, CaseIterable, Codable, Sendable { case short, long }

    /// De 2 a 5, contando você.
    public var players: Int
    /// Todos os outros lugares são do mesmo tipo.
    public var opponent: Opponent
    public var length: Length
    public var flags: Int
    /// Campos valem pontos no fim.
    public var scoresMeadows: Bool
    /// Mata fechada de só duas peças vale metade.
    public var halvesSmallForests: Bool
    /// Uma trilha ou mata incompleta ainda pontua no fim.
    public var scoresUnfinished: Bool

    public init(
        players: Int = 2, opponent: Opponent = .computer(.casual), length: Length = .long, flags: Int = 7,
        scoresMeadows: Bool = true, halvesSmallForests: Bool = false, scoresUnfinished: Bool = true
    ) {
        self.players = players
        self.opponent = opponent
        self.length = length
        self.flags = flags
        self.scoresMeadows = scoresMeadows
        self.halvesSmallForests = halvesSmallForests
        self.scoresUnfinished = scoresUnfinished
    }

    public static let playerRange = 2...5
    public static let flagRange = 5...9

    /// Quantas peças de um tipo há no saco, sem a inicial.
    public func count(of tile: Tile) -> Int { length == .short ? tile.short : tile.long }

    public var tileCount: Int { Tile.all.reduce(0) { $0 + count(of: $1) } }

    // MARK: Variantes

    public static let classic = VeredasOptions()
    /// Sem campos: as contas ficam todas à vista. Bom para aprender.
    public static let light = VeredasOptions(length: .short, flags: 6, scoresMeadows: false)
    /// Matas pequenas valem pouco e só o que fechou pontua.
    public static let strict = VeredasOptions(halvesSmallForests: true, scoresUnfinished: false)

    /// As regras de `other` com a mesa atual.
    public func with(rulesOf other: VeredasOptions) -> VeredasOptions {
        var options = other
        options.players = players
        options.opponent = opponent
        return options
    }

    var isValid: Bool { Self.playerRange.contains(players) && Self.flagRange.contains(flags) }
}
