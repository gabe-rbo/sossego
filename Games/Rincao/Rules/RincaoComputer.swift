import SuiteCore

/// Como um nível joga. Todos veem a mesma coisa; mudam o quanto calculam e o quanto erram.
@_spi(Tuning) public struct RincaoSkill: Sendable {
    public var weights = RincaoWeights.trained
    /// Tamanho do erro ao comparar jogadas, em chance de vencer.
    public var noise: Float = 0
    /// Lembra o que cada um recebeu e gastou.
    public var countsCards = true
    public var offers = 2
    public var counters = true
    public var tradeMargin: Float = 0.002
    /// Partidas imaginadas por decisão, quantas vezes cada uma dura e quantas jogadas compara. Zero: não imagina.
    public var worlds = 0
    public var turns = 4
    public var width = 4

    public init() {}

    public static func of(_ level: ComputerLevel) -> RincaoSkill {
        var skill = RincaoSkill()
        switch level {
        case .iniciante: (skill.noise, skill.countsCards, skill.offers, skill.counters) = (0.13, false, 1, false)
        case .casual: (skill.noise, skill.countsCards, skill.offers, skill.counters) = (0.055, false, 1, false)
        case .intermediario: skill.noise = 0.022
        case .forte: break
        case .mestre: (skill.worlds, skill.turns, skill.width) = (40, 4, 5)
        }
        return skill
    }
}

public struct RincaoComputer: ComputerPlayer {
    public typealias Rules = RincaoRules

    private let skill: RincaoSkill

    public init(level: ComputerLevel) { skill = .of(level) }
    @_spi(Tuning) public init(skill: RincaoSkill) { self.skill = skill }

    public func chooseMove(
        from observation: RincaoRules.Observation, seat: Seat, random: inout SeededGenerator
    ) throws -> RincaoMove {
        let view = Outlook(observation, counts: skill.countsCards)
        var planner = Planner(weights: skill.weights)
        planner.offers = skill.offers
        planner.counters = skill.counters
        planner.tradeMargin = skill.tradeMargin
        var options = planner.options(view, fresh: observation.fresh)
        if observation.table.phase == .main, !planner.isReadyToBuild(options), let offer = planner.proposal(view) {
            return .offer(offer)
        }
        if skill.worlds > 0, options.count > 1, isWorthDreaming(observation.table.phase) {
            let dream = Dream(view: observation, planner: planner, worlds: skill.worlds, turns: skill.turns, width: skill.width)
            options = try dream.rank(options, &random)
        }
        if skill.noise > 0 {
            for index in options.indices {
                // Soma de dois uniformes: erros pequenos são mais comuns.
                options[index].chance += (Float(random.int(below: 1001) + random.int(below: 1001)) / 1000 - 1) * skill.noise
            }
        }
        return planner.best(options).move
    }

    /// Responder a uma proposta ou escolher com quem fechar não muda com alguns lances a mais.
    private func isWorthDreaming(_ phase: Phase) -> Bool {
        switch phase {
        case .foundRanch, .foundRoad, .haunt, .main, .roll, .freeRoads: true
        default: false
        }
    }
}
