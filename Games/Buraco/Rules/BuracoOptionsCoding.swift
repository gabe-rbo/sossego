import SuiteCore

/// As regras que vieram depois da versão 0.1.0 são lidas com o valor que antes era fixo. Assim as partidas e as opções
/// guardadas continuam valendo, com o mesmo sentido, e `rulesVersion` não muda.
///
/// Três regras trocaram de forma: `jokers`, `mortoPenalty` e `vulnerable`. Elas ainda são escritas do jeito antigo quando
/// a mesa cabe nele, para um computador com a versão antiga poder entrar na sala. Quando não cabe, ficam de fora: aí ele
/// recusa a mesa e avisa que as versões são diferentes, em vez de contar os pontos errado.
extension BuracoOptions: Codable {
    private enum CodingKeys: String, CodingKey {
        case table, level, target, handSize, jokerCount, sets, twosFormSets, twosCanTurnNatural, pile, pileFitsMelds
        case pileNeedsHandCard
        case goingOut, mustDiscardToGoOut, mortoRule, mortoBecomesStock, openingMinimum, openingAlways
        case jokerPoints, twoPoints, acePoints, dirtyPoints, cleanPoints, bigCanastras, fullSetIsBig, goingOutPoints
        // Só da versão antiga.
        case jokers, mortoPenalty, vulnerable
    }

    private enum OldJokers: String, Codable { case none, twenty, fifty }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            table: try box.decode(Table.self, forKey: .table),
            level: try box.decode(ComputerLevel.self, forKey: .level),
            target: try box.decode(Target.self, forKey: .target),
            sets: try box.decode(SetRule.self, forKey: .sets),
            twosCanTurnNatural: try box.decode(Bool.self, forKey: .twosCanTurnNatural),
            pile: try box.decode(Pile.self, forKey: .pile),
            pileFitsMelds: try box.decode(Bool.self, forKey: .pileFitsMelds),
            goingOut: try box.decode(GoingOut.self, forKey: .goingOut),
            mustDiscardToGoOut: try box.decode(Bool.self, forKey: .mustDiscardToGoOut),
            twoPoints: try box.decode(Int.self, forKey: .twoPoints),
            bigCanastras: try box.decode(Bool.self, forKey: .bigCanastras),
            goingOutPoints: try box.decode(Int.self, forKey: .goingOutPoints))

        func read<Value: Decodable>(_ key: CodingKeys, into value: inout Value) throws {
            if let found = try box.decodeIfPresent(Value.self, forKey: key) { value = found }
        }
        if box.contains(.jokerCount) {
            try read(.jokerCount, into: &jokerCount)
            try read(.jokerPoints, into: &jokerPoints)
            try read(.mortoRule, into: &mortoPenalty)
            try read(.openingMinimum, into: &openingMinimum)
        } else {
            let jokers = try box.decode(OldJokers.self, forKey: .jokers)
            jokerCount = jokers == .none ? 0 : 4
            jokerPoints = jokers == .fifty ? 50 : 20
            mortoPenalty = try box.decode(Bool.self, forKey: .mortoPenalty) ? .ifOtherTook : .never
            openingMinimum = try box.decode(Bool.self, forKey: .vulnerable) ? 75 : 0
        }
        try read(.handSize, into: &handSize)
        try read(.twosFormSets, into: &twosFormSets)
        try read(.pileNeedsHandCard, into: &pileNeedsHandCard)
        try read(.mortoBecomesStock, into: &mortoBecomesStock)
        try read(.openingAlways, into: &openingAlways)
        try read(.acePoints, into: &acePoints)
        try read(.dirtyPoints, into: &dirtyPoints)
        try read(.cleanPoints, into: &cleanPoints)
        try read(.fullSetIsBig, into: &fullSetIsBig)
        // Um arquivo estragado ou um computador da sala não pode pedir uma distribuição impossível.
        guard Self.handSizes.contains(handSize), Self.jokerCounts.contains(jokerCount) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Regras impossíveis"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(table, forKey: .table)
        try box.encode(level, forKey: .level)
        try box.encode(target, forKey: .target)
        try box.encode(handSize, forKey: .handSize)
        try box.encode(jokerCount, forKey: .jokerCount)
        try box.encode(sets, forKey: .sets)
        try box.encode(twosFormSets, forKey: .twosFormSets)
        try box.encode(twosCanTurnNatural, forKey: .twosCanTurnNatural)
        try box.encode(pile, forKey: .pile)
        try box.encode(pileFitsMelds, forKey: .pileFitsMelds)
        try box.encode(pileNeedsHandCard, forKey: .pileNeedsHandCard)
        try box.encode(goingOut, forKey: .goingOut)
        try box.encode(mustDiscardToGoOut, forKey: .mustDiscardToGoOut)
        try box.encode(mortoPenalty, forKey: .mortoRule)
        try box.encode(mortoBecomesStock, forKey: .mortoBecomesStock)
        try box.encode(openingMinimum, forKey: .openingMinimum)
        try box.encode(openingAlways, forKey: .openingAlways)
        try box.encode(jokerPoints, forKey: .jokerPoints)
        try box.encode(twoPoints, forKey: .twoPoints)
        try box.encode(acePoints, forKey: .acePoints)
        try box.encode(dirtyPoints, forKey: .dirtyPoints)
        try box.encode(cleanPoints, forKey: .cleanPoints)
        try box.encode(bigCanastras, forKey: .bigCanastras)
        try box.encode(fullSetIsBig, forKey: .fullSetIsBig)
        try box.encode(goingOutPoints, forKey: .goingOutPoints)
        guard let jokers = oldJokers else { return }
        try box.encode(jokers, forKey: .jokers)
        try box.encode(mortoPenalty == .ifOtherTook, forKey: .mortoPenalty)
        try box.encode(openingMinimum == 75, forKey: .vulnerable)
    }

    /// Os coringas como a versão antiga os escrevia, ou `nil` se ela não sabe jogar com estas regras.
    private var oldJokers: OldJokers? {
        guard handSize == 11, !twosFormSets, !pileNeedsHandCard, mortoPenalty != .always, mortoBecomesStock, !openingAlways,
              openingMinimum == 0 || openingMinimum == 75, acePoints == 15, dirtyPoints == 100, cleanPoints == 200,
              !fullSetIsBig else { return nil }
        if jokerCount == 0 { return OldJokers.none }
        guard jokerCount == 4 else { return nil }
        return switch jokerPoints {
        case 20: .twenty
        case 50: .fifty
        default: nil
        }
    }
}
