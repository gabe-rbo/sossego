import SuiteCore

/// As regras que vieram depois da versão 0.1.0 são lidas com o valor que antes era fixo. Assim as partidas e as opções
/// guardadas continuam valendo, com o mesmo sentido, e `rulesVersion` não muda.
///
/// Quando a mesa usa uma regra que a versão antiga não conhece, o nível é escrito com outro nome. Sem ele, um computador
/// com a versão antiga recusa a sala e avisa que as versões são diferentes, em vez de jogar com outras regras.
extension TrucoOptions: Codable {
    private enum CodingKeys: String, CodingKey {
        case level, newLevel
        case table, manilhas, deck, ladder, tieLead
        case allTied, allowsCovered, showsPartner, isIronBlind, length
        case threeAndHalf, hasSpecialHand
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        level = try box.decodeIfPresent(ComputerLevel.self, forKey: .newLevel) ?? box.decode(ComputerLevel.self, forKey: .level)
        table = try box.decode(Table.self, forKey: .table)
        manilhas = try box.decode(Manilhas.self, forKey: .manilhas)
        deck = try box.decode(Deck.self, forKey: .deck)
        ladder = try box.decode(Ladder.self, forKey: .ladder)
        tieLead = try box.decode(TieLead.self, forKey: .tieLead)
        allTied = try box.decode(AllTied.self, forKey: .allTied)
        allowsCovered = try box.decode(Bool.self, forKey: .allowsCovered)
        showsPartner = try box.decode(Bool.self, forKey: .showsPartner)
        isIronBlind = try box.decode(Bool.self, forKey: .isIronBlind)
        length = try box.decodeIfPresent(Length.self, forKey: .length) ?? length
        threeAndHalf = try box.decodeIfPresent(Bool.self, forKey: .threeAndHalf) ?? threeAndHalf
        hasSpecialHand = try box.decodeIfPresent(Bool.self, forKey: .hasSpecialHand) ?? hasSpecialHand
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(level, forKey: isKnownToOldVersion ? .level : .newLevel)
        try box.encode(table, forKey: .table)
        try box.encode(manilhas, forKey: .manilhas)
        try box.encode(deck, forKey: .deck)
        try box.encode(ladder, forKey: .ladder)
        try box.encode(tieLead, forKey: .tieLead)
        try box.encode(allTied, forKey: .allTied)
        try box.encode(allowsCovered, forKey: .allowsCovered)
        try box.encode(showsPartner, forKey: .showsPartner)
        try box.encode(isIronBlind, forKey: .isIronBlind)
        try box.encode(length, forKey: .length)
        try box.encode(threeAndHalf, forKey: .threeAndHalf)
        try box.encode(hasSpecialHand, forKey: .hasSpecialHand)
    }

    /// Se a versão 0.1.0 sabe jogar com estas regras.
    private var isKnownToOldVersion: Bool {
        length == .single && !usesThreeAndHalf && hasSpecialHand && ladder != .mineiraNoveOito && tieLead != .firstTier
    }
}
