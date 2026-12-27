import CardCore
import SuiteCore

/// Como um nível joga. Todos veem o mesmo; mudam a atenção e a conta.
@_spi(Tuning) public struct CachetaSkill: Sendable {
    /// Chance em cem de descartar sem pensar.
    public var slips: Int
    /// Conta quantas cartas ainda escondidas ajudam a mão, em vez de só olhar quantas faltam.
    public var countsOuts: Bool

    public static func of(_ level: ComputerLevel) -> CachetaSkill {
        switch level {
        case .iniciante: CachetaSkill(slips: 60, countsOuts: false)
        case .casual: CachetaSkill(slips: 35, countsOuts: false)
        case .intermediario: CachetaSkill(slips: 15, countsOuts: false)
        case .forte: CachetaSkill(slips: 0, countsOuts: false)
        case .mestre: CachetaSkill(slips: 0, countsOuts: true)
        }
    }
}

/// Adversário de cacheta. Procura ficar a menos cartas de bater e, entre as opções iguais, com mais cartas
/// que ajudem.
public struct CachetaComputer: ComputerPlayer {
    public typealias Rules = CachetaRules
    typealias Slot = CachetaSolver.Slot

    private let skill: CachetaSkill

    public init(level: ComputerLevel) { skill = .of(level) }

    @_spi(Tuning) public init(skill: CachetaSkill) { self.skill = skill }

    public func chooseMove(
        from observation: CachetaObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> CachetaRules.Move {
        try Task.checkCancellation()
        switch observation.phase {
        case .over: return .nextHand
        case .claim: return .knock
        case .draw: return wantsDiscard(observation) ? .takeDiscard : .drawStock
        case .discard:
            if CachetaWin.find(observation.hand, isWild: observation.isWild) != nil { return .knock }
            return .discard(try chooseDiscard(observation, &random))
        }
    }

    /// Pegar do lixo o que aproxima da batida sempre vale: do monte só vem o acaso.
    private func wantsDiscard(_ observation: CachetaObservation) -> Bool {
        guard let top = observation.pile.last else { return false }
        let slots = observation.hand.map { Slot($0, isWild: observation.isWild($0)) }
        let ten = slots + [Slot(top, isWild: observation.isWild(top))]
        return CachetaSolver.distance(ten) < CachetaSolver.distance(slots)
    }

    private func chooseDiscard(_ observation: CachetaObservation, _ random: inout SeededGenerator) throws -> Card {
        let hand = observation.hand
        let slots = hand.map { Slot($0, isWild: observation.isWild($0)) }
        // Uma de cada carta igual, sem a que acabou de vir do lixo nem, havendo outra, um curinga.
        var seen: Set<Slot> = []
        let allowed = hand.indices.filter { hand[$0] != observation.justTaken && seen.insert(slots[$0]).inserted }
        let common = allowed.filter { !slots[$0].isWild }
        let choices = common.isEmpty ? allowed : common
        if skill.slips > 0, random.chance(skill.slips, in: 100) { return hand[random.element(of: choices)!] }

        func without(_ index: Int) -> [Slot] { Array(slots[..<index] + slots[(index + 1)...]) }
        let distances = choices.map { CachetaSolver.distance(without($0)) }
        let closest = distances.min()!
        let best = zip(choices, distances).filter { $0.1 == closest }.map(\.0)
        guard skill.countsOuts, best.count > 1 else { return hand[random.element(of: best)!] }

        let unseen = Unseen(observation)
        var scores: [(index: Int, score: Int)] = []
        for index in best {
            try Task.checkCancellation()
            scores.append((index, unseen.outs(without(index), distance: closest)))
        }
        return hand[scores.max { $0.score < $1.score }!.index]
    }
}

/// Quantas cópias de cada carta ainda podem aparecer, na visão de um lugar.
private struct Unseen {
    private var copies = [Int](repeating: 2, count: 52)
    private let wilds: Set<Int>

    init(_ observation: CachetaObservation) {
        // As minhas, as da mesa e as que os outros pegaram do lixo.
        let pickups = observation.pickups.enumerated().filter { $0.offset != observation.seat }.flatMap(\.element)
        let seen = observation.hand + [observation.vira] + observation.pile + pickups
        for card in seen { copies[CachetaSolver.Slot(card, isWild: false).type] -= 1 }
        wilds = Set([Card].decks().filter { observation.options.isWild($0, vira: observation.vira) }
            .map { CachetaSolver.Slot($0, isWild: false).type })
    }

    private func slot(_ type: Int) -> CachetaSolver.Slot {
        .init(suit: type / 13, rank: type % 13 + 1, isWild: wilds.contains(type))
    }

    /// Só uma carta perto de outra da mão, ou um curinga, pode aproximar. Evita contas à toa.
    private func canHelp(_ type: Int, _ hand: [CachetaSolver.Slot]) -> Bool {
        let (suit, rank) = (type / 13, type % 13 + 1)
        return wilds.contains(type) || hand.contains { card in
            let gap = abs(card.rank - rank)
            return card.isWild || (card.suit == suit ? gap > 0 && min(gap, 13 - gap) <= 4 : gap == 0)
        }
    }

    /// Cartas que aproximam a mão de nove da batida.
    func outs(_ hand: [CachetaSolver.Slot], distance: Int) -> Int {
        var total = 0
        for type in copies.indices where copies[type] > 0 && canHelp(type, hand) {
            if CachetaSolver.distance(hand + [slot(type)]) < distance { total += copies[type] }
        }
        return total
    }
}
