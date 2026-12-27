import SuiteCore

public struct RincaoOptions: Codable, Hashable, Sendable {
    /// Você e mais um, dois ou três do computador.
    public var players: Int
    public var level: ComputerLevel
    public var map: RincaoMap
    /// Pontos para vencer.
    public var target: Int
    /// Números bons espalhados: nenhum 6 ou 8 encosta em outro.
    public var spreadsNumbers: Bool
    /// Os trinta e seis resultados dos dados saem de um saquinho, sem repor até ele quase acabar.
    public var evenDice: Bool
    /// Quem tem mais bens que isto perde metade quando sai 7. Zero: ninguém perde.
    public var handLimit: Int
    /// Trocas entre as pessoas, além do armazém.
    public var tradesWithPeople: Bool
    /// O Saci não incomoda quem ainda tem dois pontos.
    public var sparesBeginners: Bool

    public init(
        players: Int = 4, level: ComputerLevel = .casual, map: RincaoMap = .clearing, target: Int = 10,
        spreadsNumbers: Bool = true, evenDice: Bool = false, handLimit: Int = 7, tradesWithPeople: Bool = true,
        sparesBeginners: Bool = false
    ) {
        self.players = players
        self.level = level
        self.map = map
        self.target = target
        self.spreadsNumbers = spreadsNumbers
        self.evenDice = evenDice
        self.handLimit = handLimit
        self.tradesWithPeople = tradesWithPeople
        self.sparesBeginners = sparesBeginners
    }

    public static let playerRange = 2...4
    public static let targetRange = 7...13
    public static let handLimits = [7, 9, 0]

    // MARK: Variantes

    public static let classic = RincaoOptions()
    /// Menos sorte e um Saci que espera todos começarem.
    public static let gentle = RincaoOptions(evenDice: true, handLimit: 9, sparesBeginners: true)
    public static let quick = RincaoOptions(target: 8)

    /// As regras de `other` com a mesa atual.
    public func with(rulesOf other: RincaoOptions) -> RincaoOptions {
        var options = other
        (options.players, options.level, options.map) = (players, level, map)
        return options
    }

    var isValid: Bool {
        Self.playerRange.contains(players) && Self.targetRange.contains(target) && Self.handLimits.contains(handLimit)
    }
}
