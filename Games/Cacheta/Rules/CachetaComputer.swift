import CardCore
import SuiteCore

/// Como um nível joga. Todos veem o mesmo; mudam a atenção e a conta.
@_spi(Tuning) public struct CachetaSkill: Sendable {
    /// Chance em cem de descartar sem pensar.
    public var slips: Int
    /// Conta quantas cartas ainda escondidas ajudam a mão, em vez de só olhar quantas faltam.
    public var countsOuts: Bool
    /// Sabe correr de uma mão ruim, quando a mesa deixa.
    public var runs = true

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
        case .decide: return staysIn(observation, &random) ? .stay : .run
        case .claim: return .knock
        case .draw: return wantsDiscard(observation) ? .takeDiscard : .drawStock
        case .discard:
            if CachetaWin.find(observation.hand, repeatsSuits: observation.options.repeatsSuits, isWild: observation.isWild) != nil { return .knock }
            return .discard(try chooseDiscard(observation, &random))
        }
    }

    /// Correr custa um ponto e perder jogando custa dois. O que importa é a diferença para os outros, e daí sai a
    /// chance de ganhar a rodada a partir da qual vale ficar: um quarto a dois, um terço a três, três oitavos a quatro.
    private func staysIn(_ observation: CachetaObservation, _ random: inout SeededGenerator) -> Bool {
        // Quem joga sem pensar quer sempre jogar.
        if !skill.runs { return true }
        if skill.slips > 0, random.chance(skill.slips, in: 100) { return true }
        let alive = observation.lives.count { $0 > 0 }
        let playing = observation.lives.indices.count { observation.lives[$0] > 0 && !observation.ran[$0] }
        let slots = observation.hand.map { Slot($0, isWild: observation.isWild($0)) }
        let distance = CachetaSolver.distance(slots, repeatsSuits: observation.options.repeatsSuits)
        return Self.winChance(distance: distance, playing: playing) >= Double(alive - 1) / Double(2 * alive)
    }

    /// Chance de ganhar a rodada com a mão a tantas cartas de bater. Vem de 1200 rodadas simuladas entre computadores
    /// para cada tamanho de mesa.
    static func winChance(distance: Int, playing: Int) -> Double {
        let table = switch playing {
        case ...2: [1, 0.87, 0.65, 0.49, 0.39, 0.35]
        case 3: [1, 0.86, 0.53, 0.32, 0.18, 0.14]
        default: [1, 0.86, 0.44, 0.23, 0.12, 0.06]
        }
        return distance < table.count ? table[distance] : 0
    }

    /// Pegar do lixo o que aproxima da batida sempre vale: do monte só vem o acaso.
    private func wantsDiscard(_ observation: CachetaObservation) -> Bool {
        guard let top = observation.pile.last else { return false }
        let slots = observation.hand.map { Slot($0, isWild: observation.isWild($0)) }
        let ten = slots + [Slot(top, isWild: observation.isWild(top))]
        let repeats = observation.options.repeatsSuits
        return CachetaSolver.distance(ten, repeatsSuits: repeats) < CachetaSolver.distance(slots, repeatsSuits: repeats)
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
        let distances = choices.map { CachetaSolver.distance(without($0), repeatsSuits: observation.options.repeatsSuits) }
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
    private var copies: [Int]
    private let wilds: Set<Int>
    private let repeatsSuits: Bool

    init(_ observation: CachetaObservation) {
        repeatsSuits = observation.options.repeatsSuits
        copies = [Int](repeating: 2, count: 52) + [observation.options.jokers ? 4 : 0]
        // As minhas, as da mesa e as que os outros pegaram do lixo.
        let pickups = observation.pickups.enumerated().filter { $0.offset != observation.seat }.flatMap(\.element)
        let seen = observation.hand + [observation.vira] + observation.pile + pickups
        for card in seen { copies[CachetaSolver.Slot(card, isWild: false).type] -= 1 }
        wilds = Set([Card].decks(jokersPerDeck: 1).filter { observation.options.isWild($0, vira: observation.vira) }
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
            return card.isWild || repeatsSuits && gap == 0 || (card.suit == suit ? gap > 0 && min(gap, 13 - gap) <= 4 : gap == 0)
        }
    }

    /// Cartas que aproximam a mão de nove da batida.
    func outs(_ hand: [CachetaSolver.Slot], distance: Int) -> Int {
        var total = 0
        for type in copies.indices where copies[type] > 0 && canHelp(type, hand) {
            if CachetaSolver.distance(hand + [slot(type)], repeatsSuits: repeatsSuits) < distance { total += copies[type] }
        }
        return total
    }
}
