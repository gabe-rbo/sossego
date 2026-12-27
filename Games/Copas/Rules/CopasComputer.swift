import CardCore
import SuiteCore

/// Como um nível joga. Todos veem o mesmo; mudam a memória, o cálculo e a distração.
@_spi(Tuning) public struct CopasSkill: Sendable {
    /// Distribuições sorteadas por decisão. Zero: joga só pela regra de fugir dos pontos.
    public var worlds: Int
    /// Chance em cem de jogar qualquer carta legal.
    public var slips: Int
    /// Lembra quem já mostrou não ter um naipe e para quem passou cada carta.
    public var remembers: Bool
    /// Considera acertar a lua e percebe quando outro tenta.
    public var seesMoon: Bool

    public static func of(_ level: ComputerLevel) -> CopasSkill {
        switch level {
        case .iniciante: CopasSkill(worlds: 0, slips: 45, remembers: false, seesMoon: false)
        case .casual: CopasSkill(worlds: 0, slips: 14, remembers: false, seesMoon: false)
        case .intermediario: CopasSkill(worlds: 8, slips: 0, remembers: false, seesMoon: false)
        case .forte: CopasSkill(worlds: 16, slips: 0, remembers: true, seesMoon: false)
        case .mestre: CopasSkill(worlds: 120, slips: 0, remembers: true, seesMoon: true)
        }
    }
}

/// Adversário de copas. Só usa o que o lugar dele vê: sorteia as mãos escondidas, joga cada distribuição
/// até o fim com uma política simples e escolhe a carta que menos pontos traz em média.
public struct CopasComputer: ComputerPlayer {
    public typealias Rules = CopasRules

    private let skill: CopasSkill

    public init(level: ComputerLevel) { skill = .of(level) }

    @_spi(Tuning) public init(skill: CopasSkill) { self.skill = skill }

    public func chooseMove(
        from observation: CopasObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> CopasRules.Move {
        try Task.checkCancellation()
        switch observation.phase {
        case .over: return .nextHand
        case .pass: return .pass(choosePass(observation, &random))
        case .play: return .play(try chooseCard(observation, &random))
        }
    }

    // MARK: Jogar

    private func chooseCard(_ observation: CopasObservation, _ random: inout SeededGenerator) throws -> Card {
        let base = CopasTable(observation)
        let legal = observation.hand.filter { base.engine.legal & CopasEngine.bit($0) != 0 }
        if legal.count == 1 { return legal[0] }
        if skill.slips > 0, random.chance(skill.slips, in: 100) { return random.element(of: legal)! }
        // Cartas vizinhas na mão dão no mesmo; basta testar uma de cada grupo.
        let candidates = base.distinct(legal)
        guard skill.worlds > 0 else {
            // Sem simular, a política precisa de uma distribuição qualquer, só para saber se a dama já saiu.
            var engine = base.engine
            base.fill(&engine, remembering: false, random: &random)
            let choice = engine.evasiveCard()
            return legal.first { CopasEngine.bit($0) == choice }!
        }
        let shooter = skill.seesMoon ? base.likelyShooter : nil
        let triesMoon = skill.seesMoon && base.canShoot
        var totals = [Double](repeating: 0, count: candidates.count)
        var moonTotals = totals
        for _ in 0..<skill.worlds {
            try Task.checkCancellation()
            var world = base.engine
            base.fill(&world, remembering: skill.remembers, random: &random)
            for (index, card) in candidates.enumerated() {
                var line = world
                line.play(CopasEngine.bit(card))
                var greedy = line
                line.playOut(greedy: shooter.map { 1 << $0 } ?? 0)
                totals[index] += base.cost(line.finalPoints)
                if triesMoon {
                    greedy.playOut(greedy: 1 << base.seat)
                    moonTotals[index] += base.cost(greedy.finalPoints)
                }
            }
        }
        // A lua precisa render um ponto a mais: os outros percebem e atrapalham.
        if triesMoon { for index in totals.indices { totals[index] = min(totals[index], moonTotals[index] + Double(skill.worlds)) } }
        return candidates[totals.indices.min { totals[$0] < totals[$1] }!]
    }

    // MARK: Passar

    private func choosePass(_ observation: CopasObservation, _ random: inout SeededGenerator) -> [Card] {
        if skill.slips > 20 { return Array(random.shuffled(observation.hand).prefix(3)) }
        return observation.hand
            .map { (card: $0, danger: Self.danger(of: $0, in: observation.hand, options: observation.options)) }
            .sorted { ($0.danger, $0.card.id) > ($1.danger, $1.card.id) }.prefix(3).map(\.card)
    }

    /// Quanto se quer longe da mão esta carta.
    static func danger(of card: Card, in hand: [Card], options: CopasOptions) -> Double {
        let suit = hand.filter { $0.suit == card.suit }
        let power = Double(card.power)
        if card.suit == .spades {
            // Com espadas baixas de sobra, a dama e as maiores ficam protegidas.
            let guards = suit.count { $0.power < 10 }
            if card.power < 10 { return -4 }
            return guards >= 4 ? -2 : card == .queenOfSpades ? 30 : 20 + power / 10
        }
        if options.jackOfDiamonds, card == .jackOfDiamonds { return -20 }
        let low = Double(suit.count { $0.power < 5 })
        let isHeart = card.suit == .hearts
        return power * (isHeart ? 1.25 : 1) - low * 2 + (suit.count <= 3 && !isHeart ? 4 : 0)
    }
}

/// A mesa como um lugar a conhece, pronta para receber mãos imaginadas.
struct CopasTable {
    let seat: Int
    /// A posição sem as mãos dos outros.
    private(set) var engine: CopasEngine
    private var hidden: [UInt64] = []
    private var counts: [Int]
    /// Naipes que cada lugar já mostrou não ter.
    private var voids: [UInt64] = [0, 0, 0, 0]
    /// Cartas que passei e ainda não caíram, na mão de quem recebeu.
    private var known: [UInt64] = [0, 0, 0, 0]

    init(_ observation: CopasObservation) {
        seat = observation.seat
        let options = observation.options
        engine = CopasEngine(config: .init(
            pointsOnFirstTrick: options.pointsOnFirstTrick, queenBreaksHearts: options.queenBreaksHearts,
            jackOfDiamonds: options.jackOfDiamonds, selfLosesOnMoon: options.moon == .selfLoses))
        counts = observation.handCounts
        var seen = CopasEngine.mask(observation.hand)
        engine.turn = observation.tricks.first?.leader ?? 0
        engine.isFirstTrick = true
        for trick in observation.tricks {
            engine.turn = trick.leader
            for play in trick.plays {
                let bit = CopasEngine.bit(play.card)
                if engine.played > 0, play.card.suit!.rawValue != engine.leadSuit {
                    voids[play.seat] |= CopasEngine.suitMask(engine.leadSuit)
                }
                engine.play(bit)
                seen |= bit
            }
        }
        engine.isHeartsBroken = observation.isHeartsBroken
        engine.hands[seat] = CopasEngine.mask(observation.hand)
        if observation.phase == .play, !observation.passed.isEmpty {
            let receiver = (seat + observation.passOffset) % 4
            known[receiver] = CopasEngine.mask(observation.passed) & ~seen
        }
        for index in 0..<52 where seen >> UInt64(index) & 1 == 0 { hidden.append(1 << UInt64(index)) }
    }

    /// Reparte as cartas escondidas. Lembrando, respeita os naipes que faltam e as cartas passadas.
    func fill(_ engine: inout CopasEngine, remembering: Bool, random: inout SeededGenerator) {
        for _ in 0..<(remembering ? 30 : 1) {
            var hands = engine.hands
            var room = counts
            room[seat] = 0
            var cards = hidden
            if remembering {
                for other in 0..<4 where known[other] != 0 {
                    hands[other] |= known[other]
                    room[other] -= known[other].nonzeroBitCount
                    cards.removeAll { known[other] & $0 != 0 }
                }
            }
            random.shuffle(&cards)
            if remembering {
                // Primeiro as cartas que cabem em menos lugares.
                func places(_ card: UInt64) -> Int { (0..<4).count { $0 != seat && voids[$0] & card == 0 } }
                cards = (1...3).flatMap { count in cards.filter { places($0) == count } }
                    + cards.filter { places($0) == 0 }
            }
            var isValid = true
            for card in cards {
                var total = 0
                for other in 0..<4 where !remembering || voids[other] & card == 0 { total += room[other] }
                if total == 0 {
                    isValid = false
                    break
                }
                var pick = random.int(below: total)
                for other in 0..<4 where !remembering || voids[other] & card == 0 {
                    pick -= room[other]
                    if pick < 0 {
                        hands[other] |= card
                        room[other] -= 1
                        break
                    }
                }
            }
            if isValid {
                engine.hands = hands
                return
            }
        }
        // Não achou uma distribuição que explique tudo: usa uma qualquer.
        fill(&engine, remembering: false, random: &random)
    }

    /// Uma carta de cada grupo de vizinhas equivalentes.
    func distinct(_ cards: [Card]) -> [Card] {
        let outside = hidden.reduce(engine.trick) { $0 | $1 }
        let special = CopasEngine.queen | (engine.config.jackOfDiamonds ? CopasEngine.jack : 0)
        var result: [Card] = []
        for card in cards.sorted(by: { $0.power < $1.power }) {
            let bit = CopasEngine.bit(card)
            if bit & special == 0, let previous = result.last(where: { $0.suit == card.suit }),
               CopasEngine.bit(previous) & special == 0 {
                let between = (bit - 1) & ~((CopasEngine.bit(previous) << 1) - 1)
                if between & (outside | special) == 0 { continue }
            }
            result.append(card)
        }
        return result
    }

    /// Já levei boa parte dos pontos e ninguém mais levou nenhum. Tentar antes disso custa mais do que rende.
    var canShoot: Bool {
        let penalties = CopasEngine.hearts | CopasEngine.queen
        return (engine.taken[seat] & penalties).nonzeroBitCount >= 6 && (0..<4).allSatisfy { $0 == seat || engine.taken[$0] & penalties == 0 }
    }

    /// Outro lugar já tem muitas cartas de ponto e ninguém mais tem nenhuma.
    var likelyShooter: Int? {
        let penalties = CopasEngine.hearts | CopasEngine.queen
        let owners = (0..<4).filter { engine.taken[$0] & penalties != 0 }
        guard owners.count == 1, owners[0] != seat, (engine.taken[owners[0]] & penalties).nonzeroBitCount >= 5 else { return nil }
        return owners[0]
    }

    /// Meus pontos comparados com a média dos outros.
    func cost(_ points: SIMD4<Int>) -> Double {
        Double(points[seat]) - Double(points.wrappedSum() - points[seat]) / 3
    }
}
