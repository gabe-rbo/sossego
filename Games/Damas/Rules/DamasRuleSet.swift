/// Um campo por regra em que as damas mudam de um lugar para outro.
public struct DamasRuleSet: Codable, Hashable, Sendable {
    /// Casas em cada lado, 8 ou 10.
    public var side: Int8
    /// Quem começa são as pretas, como nas damas americanas.
    public var darkStarts: Bool
    /// Havendo captura, é preciso capturar.
    public var mandatoryCapture: Bool
    /// Entre as capturas, só valem as que levam mais peças.
    public var majorityCapture: Bool
    /// A pedra também captura para trás.
    public var menCaptureBackward: Bool
    /// A dama anda quantas casas quiser.
    public var flyingKings: Bool
    /// A pedra que passa pela última fileira no meio de uma captura vira dama e segue como dama.
    public var crownsMidCapture: Bool
    /// Lances seguidos de cada lado só com damas e sem captura que dão empate.
    public var kingMoveLimit: Int8
    /// Finais de até duas peças para cada lado, com damas dos dois lados e no máximo uma pedra, empatam depois de
    /// cinco lances de cada lado.
    public var shortEndgames: Bool
    /// Três peças contra uma dama sozinha empatam depois de tantos lances de cada lado. Zero desliga.
    public var loneKingLimit: Int8
    /// Perde-ganha: vence quem ficar sem peças ou sem lances. Exige a captura obrigatória, senão ninguém captura.
    public var fewestWins: Bool

    public init(
        side: Int8 = 8, darkStarts: Bool = false, mandatoryCapture: Bool = true, majorityCapture: Bool = true,
        menCaptureBackward: Bool = true, flyingKings: Bool = true, crownsMidCapture: Bool = false,
        kingMoveLimit: Int8 = 20, shortEndgames: Bool = true, loneKingLimit: Int8 = 0,
        fewestWins: Bool = false
    ) {
        self.side = side
        self.darkStarts = darkStarts
        self.mandatoryCapture = mandatoryCapture
        self.majorityCapture = majorityCapture
        self.menCaptureBackward = menCaptureBackward
        self.flyingKings = flyingKings
        self.crownsMidCapture = crownsMidCapture
        self.kingMoveLimit = kingMoveLimit
        self.shortEndgames = shortEndgames
        self.loneKingLimit = loneKingLimit
        self.fewestWins = fewestWins
    }

    public static let sides: [Int8] = [8, 10]
    public static let kingMoveLimits: [Int8] = [15, 20, 25, 40]
    public static let loneKingLimits: [Int8] = [0, 16]

    public static let brazilian = DamasRuleSet()
    public static let international = DamasRuleSet(side: 10, kingMoveLimit: 25, loneKingLimit: 16)
    public static let russian = DamasRuleSet(majorityCapture: false, crownsMidCapture: true, kingMoveLimit: 15)
    public static let american = DamasRuleSet(
        darkStarts: true, majorityCapture: false, menCaptureBackward: false, flyingKings: false, kingMoveLimit: 40,
        shortEndgames: false)
    public static let giveaway = DamasRuleSet(fewestWins: true)

    var isValid: Bool {
        Self.sides.contains(side) && Self.kingMoveLimits.contains(kingMoveLimit)
            && Self.loneKingLimits.contains(loneKingLimit)
            && (mandatoryCapture || !fewestWins)
    }

    /// Fileiras que cada lado ocupa no começo.
    public var startingRows: Int { side == 8 ? 3 : 4 }
}
