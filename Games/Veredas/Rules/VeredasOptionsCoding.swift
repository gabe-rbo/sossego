import SuiteCore

/// O rio, o beija-flor e as peças a mais de mata vieram depois da versão 0.1.0. Um arquivo sem eles é lido como uma
/// partida que não os tem. Assim as partidas e as opções guardadas continuam valendo, e `rulesVersion` não muda.
///
/// Quando a mesa usa uma dessas opções, o tamanho é escrito com outro nome. Sem ele, um computador com a versão antiga
/// recusa a sala e avisa que as versões são diferentes, em vez de jogar com outras regras.
extension VeredasOptions: Codable {
    private enum CodingKeys: String, CodingKey {
        case players, opponent, length, newLength, flags
        case scoresMeadows, halvesSmallForests, scoresUnfinished
        case hasRiver, hasHummingbird, hasExtraWoods
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        func isOn(_ key: CodingKeys) throws -> Bool { try box.decodeIfPresent(Bool.self, forKey: key) ?? false }
        self.init(
            players: try box.decode(Int.self, forKey: .players),
            opponent: try box.decode(Opponent.self, forKey: .opponent),
            length: try box.decodeIfPresent(Length.self, forKey: .newLength) ?? box.decode(Length.self, forKey: .length),
            flags: try box.decode(Int.self, forKey: .flags),
            scoresMeadows: try box.decode(Bool.self, forKey: .scoresMeadows),
            halvesSmallForests: try box.decode(Bool.self, forKey: .halvesSmallForests),
            scoresUnfinished: try box.decode(Bool.self, forKey: .scoresUnfinished),
            hasRiver: try isOn(.hasRiver), hasHummingbird: try isOn(.hasHummingbird), hasExtraWoods: try isOn(.hasExtraWoods))
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        let isKnownToOldVersion = !hasRiver && !hasHummingbird && !hasExtraWoods
        try box.encode(players, forKey: .players)
        try box.encode(opponent, forKey: .opponent)
        try box.encode(length, forKey: isKnownToOldVersion ? .length : .newLength)
        try box.encode(flags, forKey: .flags)
        try box.encode(scoresMeadows, forKey: .scoresMeadows)
        try box.encode(halvesSmallForests, forKey: .halvesSmallForests)
        try box.encode(scoresUnfinished, forKey: .scoresUnfinished)
        guard !isKnownToOldVersion else { return }
        try box.encode(hasRiver, forKey: .hasRiver)
        try box.encode(hasHummingbird, forKey: .hasHummingbird)
        try box.encode(hasExtraWoods, forKey: .hasExtraWoods)
    }
}
