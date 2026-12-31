import SuiteCore

/// As regras que vieram depois da versão 0.1.0 são lidas com o valor que antes era fixo. Assim as partidas e as opções
/// guardadas continuam valendo, com o mesmo sentido, e `rulesVersion` não muda.
///
/// Quando a mesa usa uma regra que a versão antiga não conhece, o nível é escrito com outro nome. Sem ele, um computador
/// com a versão antiga recusa a sala e avisa que as versões são diferentes, em vez de jogar com outras regras.
extension MauMauOptions: Codable {
    private enum CodingKeys: String, CodingKey {
        case level, newLevel
        case players, length, handSize, draw, jokers
        case stacks, nines, announces, endsOnSpecial, deckKind
        case ace, eightSkips, queenReverses, jackOnJack
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        level = try box.decodeIfPresent(ComputerLevel.self, forKey: .newLevel) ?? box.decode(ComputerLevel.self, forKey: .level)
        players = try box.decode(Int.self, forKey: .players)
        length = try box.decode(Length.self, forKey: .length)
        handSize = try box.decode(Int.self, forKey: .handSize)
        draw = try box.decode(Draw.self, forKey: .draw)
        jokers = try box.decode(Bool.self, forKey: .jokers)
        stacks = try box.decode(Bool.self, forKey: .stacks)
        nines = try box.decode(Bool.self, forKey: .nines)
        announces = try box.decode(Bool.self, forKey: .announces)
        endsOnSpecial = try box.decode(Bool.self, forKey: .endsOnSpecial)
        deckKind = try box.decodeIfPresent(Deck.self, forKey: .deckKind) ?? deckKind
        ace = try box.decodeIfPresent(Ace.self, forKey: .ace) ?? ace
        eightSkips = try box.decodeIfPresent(Bool.self, forKey: .eightSkips) ?? eightSkips
        queenReverses = try box.decodeIfPresent(Bool.self, forKey: .queenReverses) ?? queenReverses
        jackOnJack = try box.decodeIfPresent(Bool.self, forKey: .jackOnJack) ?? jackOnJack
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(level, forKey: isKnownToOldVersion ? .level : .newLevel)
        try box.encode(players, forKey: .players)
        try box.encode(length, forKey: .length)
        try box.encode(handSize, forKey: .handSize)
        try box.encode(draw, forKey: .draw)
        try box.encode(jokers, forKey: .jokers)
        try box.encode(stacks, forKey: .stacks)
        try box.encode(nines, forKey: .nines)
        try box.encode(announces, forKey: .announces)
        try box.encode(endsOnSpecial, forKey: .endsOnSpecial)
        try box.encode(deckKind, forKey: .deckKind)
        try box.encode(ace, forKey: .ace)
        try box.encode(eightSkips, forKey: .eightSkips)
        try box.encode(queenReverses, forKey: .queenReverses)
        try box.encode(jackOnJack, forKey: .jackOnJack)
    }

    /// Se a versão 0.1.0 sabe jogar com estas regras.
    private var isKnownToOldVersion: Bool {
        deckKind == .full && ace == .skips && !eightSkips && queenReverses && jackOnJack
    }
}
