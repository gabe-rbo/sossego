/// O perde-ganha veio depois da versão 0.1.0. As partidas e as opções guardadas antes dele são lidas sem ele e continuam
/// valendo, e `rulesVersion` não muda.
///
/// No perde-ganha a captura é sempre obrigatória, e por isso ela não é escrita. Sem esse campo, um computador com a versão
/// antiga recusa a sala e avisa que as versões são diferentes, em vez de dar a vitória ao outro lado.
extension DamasRuleSet: Codable {
    private enum CodingKeys: String, CodingKey {
        case side, darkStarts, mandatoryCapture, majorityCapture, menCaptureBackward, flyingKings, crownsMidCapture
        case kingMoveLimit, shortEndgames, loneKingLimit, fewestWins
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        fewestWins = try box.decodeIfPresent(Bool.self, forKey: .fewestWins) ?? false
        mandatoryCapture = try fewestWins || box.decode(Bool.self, forKey: .mandatoryCapture)
        side = try box.decode(Int8.self, forKey: .side)
        darkStarts = try box.decode(Bool.self, forKey: .darkStarts)
        majorityCapture = try box.decode(Bool.self, forKey: .majorityCapture)
        menCaptureBackward = try box.decode(Bool.self, forKey: .menCaptureBackward)
        flyingKings = try box.decode(Bool.self, forKey: .flyingKings)
        crownsMidCapture = try box.decode(Bool.self, forKey: .crownsMidCapture)
        kingMoveLimit = try box.decode(Int8.self, forKey: .kingMoveLimit)
        shortEndgames = try box.decode(Bool.self, forKey: .shortEndgames)
        loneKingLimit = try box.decode(Int8.self, forKey: .loneKingLimit)
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        if fewestWins {
            try box.encode(true, forKey: .fewestWins)
        } else {
            try box.encode(mandatoryCapture, forKey: .mandatoryCapture)
        }
        try box.encode(side, forKey: .side)
        try box.encode(darkStarts, forKey: .darkStarts)
        try box.encode(majorityCapture, forKey: .majorityCapture)
        try box.encode(menCaptureBackward, forKey: .menCaptureBackward)
        try box.encode(flyingKings, forKey: .flyingKings)
        try box.encode(crownsMidCapture, forKey: .crownsMidCapture)
        try box.encode(kingMoveLimit, forKey: .kingMoveLimit)
        try box.encode(shortEndgames, forKey: .shortEndgames)
        try box.encode(loneKingLimit, forKey: .loneKingLimit)
    }
}
