import SuiteCore

public struct ConchavoOptions: Codable, Hashable, Sendable {
    /// De 2 a 6, contando você.
    public var players: Int
    public var level: ComputerLevel
    /// Cartas de cada papel no baralho.
    public var copies: Int
    public var startingCoins: Int
    /// Só com dois jogadores: quem começa recebe uma moeda a menos.
    public var handicapsStarter: Bool
    /// Com tantas moedas, o escândalo é obrigatório.
    public var forcedScandal: Bool
    /// O advogado que barra uma denúncia fica com metade do que foi pago.
    public var paysLawyer: Bool
    /// O malandro que barra a vaquinha fica com uma das moedas.
    public var paysTrickster: Bool

    public init(
        players: Int = 4, level: ComputerLevel = .casual, copies: Int = 3, startingCoins: Int = 2,
        handicapsStarter: Bool = true, forcedScandal: Bool = true, paysLawyer: Bool = true, paysTrickster: Bool = true
    ) {
        self.players = players
        self.level = level
        self.copies = copies
        self.startingCoins = startingCoins
        self.handicapsStarter = handicapsStarter
        self.forcedScandal = forcedScandal
        self.paysLawyer = paysLawyer
        self.paysTrickster = paysTrickster
    }

    public static let playerRange = 2...6
    public static let copyRange = 3...5
    public static let coinRange = 0...4

    public static let scandalCost = 7
    public static let denounceCost = 4
    public static let forcedCoins = 10

    public static let classic = ConchavoOptions()
    /// Mais dinheiro no começo: as acusações começam logo.
    public static let quick = ConchavoOptions(startingCoins: 4)
    /// Barrar não dá lucro.
    public static let dry = ConchavoOptions(paysLawyer: false, paysTrickster: false)

    /// As regras de `other` com a mesa atual.
    public func with(rulesOf other: ConchavoOptions) -> ConchavoOptions {
        var options = other
        options.players = players
        options.level = level
        return options
    }

    var isValid: Bool {
        Self.playerRange.contains(players) && Self.copyRange.contains(copies) && Self.coinRange.contains(startingCoins)
    }
}
