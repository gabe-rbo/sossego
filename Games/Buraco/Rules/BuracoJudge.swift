import CardCore
import Foundation

/// Como um nível joga. Todos veem o mesmo; mudam a memória, o cuidado e o quanto calculam.
@_spi(Tuning) public struct BuracoSkill: Sendable {
    /// Lembra as cartas cobertas do lixo e as que cada um levou.
    public var remembers: Bool
    /// Quanto pesa o risco de o próximo jogador aproveitar o descarte.
    public var caution: Double
    /// Quanto entende que vale a pena caminhar para canastra, morto e batida.
    public var foresight: Double
    /// Desvio, em pontos, no valor que atribui a cada alternativa.
    public var noise: Double
    /// Linhas que guarda ao procurar a melhor ordem de baixar.
    public var beam: Int
    /// Compras imaginadas antes de decidir entre o monte e o lixo.
    public var draws: Int
    /// Só para calibrar: o normal é escolher os pesos pelas regras da mesa.
    public var weights: BuracoWeights?
}

/// Pesos da avaliação, em pontos. Os valores vieram de torneios entre versões.
@_spi(Tuning) public struct BuracoWeights: Sendable {
    public var progress = 1.0
    public var clean = 185.0
    public var exit = 110.0
    public var hasExit = 50.0
    public var exposure = 0.4
    public var neighbor = 8.0
    public var gapNeighbor = 5.0
    public var pair = 10.0
    public var tableFit = 14.0
    public var wild = 55.0
    public var morto = 190.0
    public var pace = 3.0
    public var goingOut = 130.0
    public var pileWorth = 9.0
    public var formChance = 1.0
    public var draw = 0.0
    public init() {}

    /// Sem trinca de qualquer valor, só as vizinhas do mesmo naipe formam jogo, e elas valem mais.
    static func tuned(for options: BuracoOptions) -> BuracoWeights {
        var weights = BuracoWeights()
        if options.sets != .any { (weights.neighbor, weights.morto, weights.goingOut) = (13, 140, 100) }
        return weights
    }
}

/// Dá nota, em pontos esperados para o próprio lado, a posições da vez de um lugar.
///
/// Só usa a observação: `state` pode ser uma posição imaginada, e daqui saem apenas os jogos da mesa,
/// as contagens e a mão do próprio lugar.
struct BuracoJudge {
    let seat: Int
    let team: Int
    let options: BuracoOptions
    let skill: BuracoSkill
    let weights: BuracoWeights
    /// Cópias de cada carta que podem estar escondidas, por naipe e posição (1 a 14), e os curingas.
    private var unseen = [Double](repeating: 0, count: 4 * 15)
    private var hiddenTotal = 1.0
    /// Chance de o próximo jogador ter ao menos uma cópia.
    private var held = [Double](repeating: 0, count: 4 * 15)
    private var heldWild = 0.0
    private let next: Int

    init(_ observation: BuracoObservation, skill: BuracoSkill) {
        seat = observation.seat
        options = observation.options
        team = options.team(of: seat)
        self.skill = skill
        weights = skill.weights ?? .tuned(for: observation.options)
        next = (seat + 1) % options.seatCount

        for suit in 0..<4 { for rank in 1...13 { unseen[suit * 15 + rank] = 2 } }
        var jokers = Double(options.jokerCount)
        func see(_ card: Card) {
            if let slot = Self.slot(card) { unseen[slot] = max(0, unseen[slot] - 1) } else { jokers -= 1 }
        }
        observation.hand.forEach(see)
        observation.melds.forEach { $0.forEach { $0.cards.forEach(see) } }
        let remembersPile = skill.remembers || options.pile == .open
        (remembersPile ? observation.pile[...] : observation.pile.suffix(1)).forEach(see)
        let known = skill.remembers ? observation.known : observation.known.map { _ in [] }
        for other in known.indices where other != seat { known[other].forEach(see) }
        for suit in 0..<4 { unseen[suit * 15 + 14] = unseen[suit * 15 + 1] }

        hiddenTotal = max(1, (0..<4).reduce(jokers) { sum, suit in
            sum + unseen[(suit * 15 + 1)...(suit * 15 + 13)].reduce(0, +)
        })
        let hiddenInHand = Double(observation.handCounts[next] - known[next].count)
        let miss = max(0, 1 - hiddenInHand / hiddenTotal)
        for slot in unseen.indices { held[slot] = 1 - pow(miss, unseen[slot]) }
        var wilds = jokers
        for suit in 0..<4 { wilds += unseen[suit * 15 + 2] }
        heldWild = 1 - pow(miss, wilds)
        for card in known[next] {
            if let slot = Self.slot(card) {
                held[slot] = 1
                if card.rank == .ace { held[slot + 13] = 1 }
                if card.rank == .two { heldWild = 1 }
            } else {
                heldWild = 1
            }
        }
    }

    private static func slot(_ card: Card) -> Int? {
        guard let rank = card.rank, let suit = card.suit else { return nil }
        return suit.rawValue * 15 + rank.rawValue
    }

    // MARK: Ritmo da rodada

    /// Vezes que ainda restam para cada um, de 0 a 1; cai também quando o outro lado está para bater.
    private func timeLeft(_ state: BuracoRules.State) -> Double {
        let cards = Double(state.stock.count + (options.mortoBecomesStock ? state.mortos.count * BuracoRules.mortoSize : 0))
        var time = min(1, cards / Double(options.seatCount) / 9)
        if state.canGoOut(team: 1 - team) {
            let closest = state.hands.indices.filter { options.team(of: $0) != team }.map { state.hands[$0].count }.min()!
            time = min(time, 0.15 + Double(closest) * 0.07)
        }
        return time
    }

    // MARK: Jogos da mesa

    private static let progress: [Double] = [0, 0, 0, 0.13, 0.24, 0.42, 0.66]

    /// Chance de um jogo com menos de sete cartas virar canastra.
    private func canastraChance(_ meld: Meld, hand: [Double], time: Double) -> Double {
        let need = 7 - meld.cards.count
        // Só outros 2 entram em um jogo de 2: é preciso juntar sete dos oito, e a tabela não vale.
        if meld.kind == .set(.two) {
            var (inHand, hidden) = (0.0, 0.0)
            for suit in 0..<4 { inHand += hand[suit * 15 + 2]; hidden += unseen[suit * 15 + 2] }
            return Self.chance(ofAtLeast: need - Int(inHand), from: Int(hidden), each: 0.45 * time)
        }
        var outs = 0.0
        switch meld.kind {
        case .sequence(let suit):
            let high = meld.low + meld.cards.count - 1
            for position in max(1, meld.low - need)...min(14, high + need) where position < meld.low || position > high {
                let slot = suit.rawValue * 15 + position
                outs += min(1.5, unseen[slot] * 0.6 + hand[slot] * 2)
            }
        case .set(let rank):
            for suit in 0..<4 { outs += unseen[suit * 15 + rank.rawValue] * 0.6 + hand[suit * 15 + rank.rawValue] * 2 }
        }
        return weights.progress * Self.progress[meld.cards.count] * time * min(1.15, 0.25 + 0.75 * outs / Double(need) / 1.2)
    }

    /// Chance de sair ao menos `count` de `total` cartas, cada uma com a mesma chance.
    private static func chance(ofAtLeast count: Int, from total: Int, each: Double) -> Double {
        guard count > 0 else { return 1 }
        guard count <= total else { return 0 }
        var ways = 1.0, sum = 0.0
        for hits in 0...total {
            if hits > 0 { ways *= Double(total - hits + 1) / Double(hits) }
            if hits >= count { sum += ways * pow(each, Double(hits)) * pow(1 - each, Double(total - hits)) }
        }
        return sum
    }

    /// Quanto vale chegar à canastra com este jogo.
    private func canastraWorth(_ meld: Meld) -> Double {
        if meld.kind == .set(.two) { return 1000 }
        return meld.isClean ? weights.clean * Double(options.cleanPoints) / 200 : Double(options.dirtyPoints)
    }

    private func meldsValue(_ state: BuracoRules.State, hand: [Double], time: Double) -> Double {
        var total = 0.0, bestExit = 0.0
        for meld in state.melds[team] {
            total += Double(options.points(meld.cards) + meld.bonus(options))
            if !meld.isCanastra {
                let chance = canastraChance(meld, hand: hand, time: time) * skill.foresight
                total += chance * canastraWorth(meld)
                if meld.isClean || options.goingOut == .any { bestExit = max(bestExit, chance) }
            } else if options.bigCanastras, meld.isClean, meld.isSequence {
                let count = meld.cards.count
                let step: Double = switch count {
                case ..<10: 6
                case 10: 25
                case 11: 60
                case 12, 13: 130
                default: 0
                }
                total += step * time * skill.foresight
            } else if options.fullSetIsBig, meld.isClean, case .set(let rank) = meld.kind, meld.cards.count == 7 {
                // Falta uma carta para os 1000.
                var eighth = 0.0
                for suit in 0..<4 { eighth += hand[suit * 15 + rank.rawValue] + unseen[suit * 15 + rank.rawValue] * 0.45 * time }
                total += min(1, eighth) * Double(1000 - options.cleanPoints) * skill.foresight
            }
        }
        let hasExit = state.melds[team].contains { $0.allowsGoingOut(options) }
        return total + (hasExit ? weights.hasExit : bestExit * weights.exit) * skill.foresight
    }

    // MARK: Mão

    private func counts(_ hand: [Card]) -> [Double] {
        var counts = [Double](repeating: 0, count: 4 * 15)
        for card in hand {
            guard let slot = Self.slot(card) else { continue }
            counts[slot] += 1
            if card.rank == .ace { counts[slot + 13] += 1 }
        }
        return counts
    }

    /// O que não depende de cada carta: quão perto a mão está do morto ou da batida.
    private func paceValue(count: Int, state: BuracoRules.State) -> Double {
        let count = Double(count)
        if state.canTakeMorto(team: team) {
            return weights.morto * exp(-count / weights.pace) * skill.foresight
        }
        if state.canGoOut(team: team) { return Double(30 + options.goingOutPoints) * exp(-count / 4) * skill.foresight }
        return count <= 2 ? -25 * skill.foresight : 0
    }

    /// Quanto uma carta ajuda na mão: vizinhas, pares e jogos da mesa em que ela quase cabe.
    /// `fromHand` é a parte que vem de outras cartas da mão, e que elas também perdem sem esta.
    private func use(of card: Card, _ counts: [Double], state: BuracoRules.State) -> (value: Double, fromHand: Double) {
        guard let rank = card.rank, let suit = card.suit, rank != .two else {
            return (card.isJoker ? weights.wild + 10 : weights.wild, 0)
        }
        var best = lineUse(suit: suit, position: rank.rawValue, counts, state: state)
        if rank == .ace {
            let high = lineUse(suit: suit, position: 14, counts, state: state)
            if high.value > best.value { best = high }
        }
        if options.sets.allows(rank) {
            var pairs = -1.0
            for other in 0..<4 { pairs += counts[other * 15 + rank.rawValue] }
            best.value += min(2, pairs) * weights.pair
            best.fromHand += min(2, pairs) * weights.pair
            for meld in state.melds[team] where meld.kind == .set(rank) { best.value += weights.tableFit }
        }
        return best
    }

    private func lineUse(
        suit: Suit, position: Int, _ counts: [Double], state: BuracoRules.State
    ) -> (value: Double, fromHand: Double) {
        let base = suit.rawValue * 15
        var inHand = 0.0, outside = 0.0
        func near(_ offset: Int, _ weight: Double) {
            let other = position + offset
            guard other >= 1, other <= 14 else { return }
            if counts[base + other] > 0 { inHand += weight } else { outside += unseen[base + other] * weight * 0.09 }
        }
        near(-1, weights.neighbor)
        near(1, weights.neighbor)
        near(-2, weights.gapNeighbor)
        near(2, weights.gapNeighbor)
        // Duas iguais não cabem na mesma sequência, e as vizinhas não perdem nada com uma a menos.
        let isDouble = position != 1 && position != 14 && counts[base + position] > 1
        var value = (inHand + outside) * (isDouble ? 0.6 : 1)
        for meld in state.melds[team] where meld.kind == .sequence(suit) {
            switch max(meld.low - position, position - (meld.low + meld.cards.count - 1)) {
            case 1: value += weights.tableFit
            case 2: value += weights.tableFit / 2
            case 3: value += weights.tableFit / 4
            default: break
            }
        }
        return (value, isDouble ? 0 : inHand)
    }

    // MARK: Descarte

    /// Pontos que se espera entregar ao próximo jogador com este descarte.
    func danger(of card: Card, in state: BuracoRules.State) -> Double {
        guard skill.caution > 0 else { return 0 }
        let opponents = state.melds[1 - team]
        let time = timeLeft(state)
        var chance = 0.0, gain = Double(options.points(card)) + 10
        for meld in opponents {
            guard let grown = meld.adding([card], options: options) else { continue }
            chance = max(chance, chanceOfTaking(card, into: meld))
            gain = max(gain, Double(options.points(card) + grown.bonus(options) - meld.bonus(options)) + 14)
        }
        if chance < 1 { chance = max(chance, min(1, formChance(card) * weights.formChance)) }
        let wild = card.isJoker || card.rank == .two
        if wild { gain += 35 }
        let pileWorth = options.pile == .closed ? min(110, Double(state.pile.count) * weights.pileWorth) * time : 0
        return skill.caution * chance * (gain + pileWorth)
    }

    /// Chance de o próximo jogador poder levar o lixo com esta carta, que cabe neste jogo dele.
    private func chanceOfTaking(_ card: Card, into meld: Meld) -> Double {
        if options.pile == .open { return 1 }
        guard options.pileFitsMelds else { return 0.4 }
        guard options.pileNeedsHandCard else { return 1 }
        // Precisa ter também outra carta que caiba no mesmo jogo.
        var miss = 1.0
        if meld.adding([card, .joker(0, deck: 0)], options: options) != nil { miss *= 1 - heldWild * 0.35 }
        for suit in Suit.allCases {
            for rank in Rank.allCases where rank != .two && held[suit.rawValue * 15 + rank.rawValue] > 0 {
                if meld.adding([card, Card(rank, suit)], options: options) != nil {
                    miss *= 1 - held[suit.rawValue * 15 + rank.rawValue]
                }
            }
        }
        return 1 - miss
    }

    /// Chance de o próximo jogador formar um jogo novo com a carta e duas da mão.
    private func formChance(_ card: Card) -> Double {
        guard let rank = card.rank, let suit = card.suit, rank != .two else { return 0.75 }
        let base = suit.rawValue * 15
        var miss = 1.0
        for position in rank == .ace ? [1, 14] : [rank.rawValue] {
            func has(_ offset: Int) -> Double {
                (1...14).contains(position + offset) ? held[base + position + offset] : 0
            }
            let (a, b, c, d) = (has(-2), has(-1), has(1), has(2))
            miss *= (1 - a * b) * (1 - b * c) * (1 - c * d)
            let filler = heldWild * 0.35
            miss *= (1 - a * filler) * (1 - b * filler) * (1 - c * filler) * (1 - d * filler)
        }
        if options.sets.allows(rank) {
            var expected = 0.0
            for other in 0..<4 { expected += held[other * 15 + rank.rawValue] }
            miss *= 1 - min(0.8, expected * expected * 0.22)
            miss *= 1 - min(1, expected) * heldWild * 0.25
        }
        return 1 - miss
    }

    // MARK: Posição

    /// Nota de terminar a vez aqui com o melhor descarte, ou da batida, ou do morto direto.
    func stand(_ state: BuracoRules.State, tookMortoNow: Bool) -> (value: Double, discard: Card?) {
        if state.phase == .over { return (goingOutValue(state), nil) }
        let time = timeLeft(state)
        let empty = [Double](repeating: 0, count: 4 * 15)
        // As onze cartas do morto são desconhecidas até serem pegas.
        if tookMortoNow { return (meldsValue(state, hand: empty, time: time) + (weights.morto + 30) * skill.foresight, nil) }
        let hand = state.hands[seat]
        if hand.count == 1 {
            let card = hand[0]
            if state.canTakeMorto(team: team) {
                return (meldsValue(state, hand: empty, time: time) + weights.morto * skill.foresight - danger(of: card, in: state), card)
            }
            return (goingOutValue(state), card)
        }
        let counts = counts(hand)
        let exposure = 1 - (1 - weights.exposure) * time
        // O que a mão perde sem cada carta: o valor dela e o que ela dava às vizinhas.
        var total = meldsValue(state, hand: counts, time: time) + paceValue(count: hand.count - 1, state: state)
        let losses = hand.map { card -> Double in
            let points = Double(options.points(card)) * exposure
            let use = use(of: card, counts, state: state)
            total += use.value * time - points
            return (use.value + use.fromHand) * time - points
        }
        var best = (value: -Double.infinity, discard: Card?.none)
        for (card, loss) in zip(hand, losses) where card != state.blocked && total - loss > best.value {
            let value = total - loss - danger(of: card, in: state)
            if value > best.value { best = (value, card) }
        }
        return best
    }

    /// Bater agora: os pontos da mesa, o bônus e o que os outros perdem com a mão cheia.
    private func goingOutValue(_ state: BuracoRules.State) -> Double {
        var total = Double(options.goingOutPoints) + weights.goingOut
        for meld in state.melds[team] { total += Double(options.points(meld.cards) + meld.bonus(options)) }
        for other in state.hands.indices where other != seat {
            let points = Double(state.hands[other].count) * 8.5
            total += options.team(of: other) == team ? -points : points
        }
        if !state.tookMorto[1 - team], state.losesWithoutMorto(team: 1 - team) { total += 100 }
        return total
    }
}
