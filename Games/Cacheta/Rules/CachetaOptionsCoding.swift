import SuiteCore

/// As regras que vieram depois da versão 0.1.0 são lidas com o valor que antes era fixo. Assim as partidas e as opções
/// guardadas continuam valendo, com o mesmo sentido, e `rulesVersion` não muda.
///
/// Quando a mesa usa uma regra que a versão antiga não conhece, o nível é escrito com outro nome. Sem ele, um computador
/// com a versão antiga recusa a sala e avisa que as versões são diferentes, em vez de jogar com outras regras.
extension CachetaOptions: Codable {
    private enum CodingKeys: String, CodingKey {
        case level, newLevel
        case players, lives, wild, claimsOutOfTurn, tenCardsCostTwo
        case discardedWildIsPlain, jokers, repeatsSuits, allowsRunning
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        level = try box.decodeIfPresent(ComputerLevel.self, forKey: .newLevel) ?? box.decode(ComputerLevel.self, forKey: .level)
        players = try box.decode(Int.self, forKey: .players)
        lives = try box.decode(Lives.self, forKey: .lives)
        wild = try box.decode(Wild.self, forKey: .wild)
        claimsOutOfTurn = try box.decode(Bool.self, forKey: .claimsOutOfTurn)
        tenCardsCostTwo = try box.decode(Bool.self, forKey: .tenCardsCostTwo)
        discardedWildIsPlain = try box.decode(Bool.self, forKey: .discardedWildIsPlain)
        jokers = try box.decodeIfPresent(Bool.self, forKey: .jokers) ?? jokers
        repeatsSuits = try box.decodeIfPresent(Bool.self, forKey: .repeatsSuits) ?? repeatsSuits
        allowsRunning = try box.decodeIfPresent(Bool.self, forKey: .allowsRunning) ?? allowsRunning
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(level, forKey: isKnownToOldVersion ? .level : .newLevel)
        try box.encode(players, forKey: .players)
        try box.encode(lives, forKey: .lives)
        try box.encode(wild, forKey: .wild)
        try box.encode(claimsOutOfTurn, forKey: .claimsOutOfTurn)
        try box.encode(tenCardsCostTwo, forKey: .tenCardsCostTwo)
        try box.encode(discardedWildIsPlain, forKey: .discardedWildIsPlain)
        try box.encode(jokers, forKey: .jokers)
        try box.encode(repeatsSuits, forKey: .repeatsSuits)
        try box.encode(allowsRunning, forKey: .allowsRunning)
    }

    /// Se a versão 0.1.0 sabe jogar com estas regras.
    private var isKnownToOldVersion: Bool {
        wild != .deuces && !jokers && !repeatsSuits && !allowsRunning
    }
}
