import SuiteCore

/// As regras que vieram depois da versão 0.1.0 são lidas com o valor que antes era fixo. Assim as partidas e as opções
/// guardadas continuam valendo, com o mesmo sentido, e `rulesVersion` não muda.
///
/// Quando a mesa usa uma regra que a versão antiga não conhece, o nível é escrito com outro nome. Sem ele, um computador
/// com a versão antiga recusa a sala e avisa que as versões são diferentes, em vez de jogar com outras regras.
extension DominoOptions: Codable {
    private enum CodingKeys: String, CodingKey {
        case level, newLevel
        case table, scoring, length, stock, opener
        case blockedCount, blockedTie, redeals
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        level = try box.decodeIfPresent(ComputerLevel.self, forKey: .newLevel) ?? box.decode(ComputerLevel.self, forKey: .level)
        table = try box.decode(Table.self, forKey: .table)
        scoring = try box.decode(Scoring.self, forKey: .scoring)
        length = try box.decode(Length.self, forKey: .length)
        stock = try box.decode(Stock.self, forKey: .stock)
        opener = try box.decode(Opener.self, forKey: .opener)
        blockedCount = try box.decode(BlockedCount.self, forKey: .blockedCount)
        blockedTie = try box.decode(BlockedTie.self, forKey: .blockedTie)
        redeals = try box.decodeIfPresent(Bool.self, forKey: .redeals) ?? redeals
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(level, forKey: isKnownToOldVersion ? .level : .newLevel)
        try box.encode(table, forKey: .table)
        try box.encode(scoring, forKey: .scoring)
        try box.encode(length, forKey: .length)
        try box.encode(stock, forKey: .stock)
        try box.encode(opener, forKey: .opener)
        try box.encode(blockedCount, forKey: .blockedCount)
        try box.encode(blockedTie, forKey: .blockedTie)
        try box.encode(redeals, forKey: .redeals)
    }

    /// Se a versão 0.1.0 sabe jogar com estas regras.
    private var isKnownToOldVersion: Bool {
        table != .solo && scoring != .ends && !redeals
    }
}
