import CardCore
import SuiteCore

/// As 1326 mãos de duas cartas e a força de cada uma, em posições de 0, a pior, a 1.
enum PoquerCombos {
    /// Os bits de cada mão, na conta de `HandRank`.
    static let masks: [UInt64] = {
        let bits = [Card].decks(1).map(\.bit)
        return bits.indices.flatMap { a in bits[..<a].map { $0 | bits[a] } }
    }()

    static let bits: [UInt64] = [Card].decks(1).map(\.bit)

    /// Antes do flop: quanto cada mão ganha contra duas mãos quaisquer, em um sorteio sempre igual.
    static let preflop: [Double] = {
        var random = SeededGenerator(seed: 1)
        var known: [Int: Double] = [:]
        let strengths = masks.map { mask -> Double in
            let key = shape(mask)
            if let value = known[key] { return value }
            var wins = 0.0
            let count = 1500
            for _ in 0..<count {
                var used = mask
                let a = draw(2, &used, &random), b = draw(2, &used, &random), board = draw(5, &used, &random)
                let mine = HandRank(mask: mask | board), best = max(HandRank(mask: a | board), HandRank(mask: b | board))
                wins += mine > best ? 1 : mine == best ? 0.5 : 0
            }
            known[key] = wins / Double(count)
            return wins / Double(count)
        }
        return positions(strengths)
    }()

    /// Mãos que só trocam de naipe são a mesma antes do flop.
    private static func shape(_ mask: UInt64) -> Int {
        let first = mask.trailingZeroBitCount, second = 63 - mask.leadingZeroBitCount
        let (low, high) = (min(first % 16, second % 16), max(first % 16, second % 16))
        return (high * 13 + low) * 2 + (first / 16 == second / 16 ? 1 : 0)
    }

    /// Tira `count` cartas ainda não usadas.
    @inline(__always) static func draw(_ count: Int, _ used: inout UInt64, _ random: inout SeededGenerator) -> UInt64 {
        var result: UInt64 = 0
        for _ in 0..<count {
            var bit: UInt64
            repeat { bit = bits[random.int(below: 52)] } while used & bit != 0
            used |= bit
            result |= bit
        }
        return result
    }

    /// A força com três cartas ou mais na mesa. Quem está perto de uma sequência ou de um flush sobe um pouco.
    static func strengths(board: UInt64, count: Int) -> [Double] {
        positions(masks.map { mask in
            if mask & board != 0 { return -1 }
            let score = Double(HandRank(mask: mask | board).score) / Double(1 << 39)
            return count < 5 ? score + draws(mask, board) * (count == 3 ? 1 : 0.5) : score
        })
    }

    private static func draws(_ mask: UInt64, _ board: UInt64) -> Double {
        let all = mask | board
        var bonus = 0.0
        var any: UInt64 = 0
        for suit in 0..<4 as Range<UInt64> {
            let cards = all >> (suit * 16) & 0x1FFF, own = mask >> (suit * 16) & 0x1FFF
            if cards.nonzeroBitCount == 4, own != 0 { bonus = 0.9 }
            any |= cards
        }
        let low = any << 1 | any >> 12
        if low & low << 1 & low << 2 & low << 3 != 0 { bonus += 0.6 }
        return bonus
    }

    /// Troca cada força pela fração das mãos possíveis que ela bate.
    static func positions(_ strengths: [Double]) -> [Double] {
        let order = strengths.indices.filter { strengths[$0] >= 0 }.sorted { strengths[$0] < strengths[$1] }
        var result = [Double](repeating: -1, count: strengths.count)
        var start = 0
        while start < order.count {
            var end = start
            while end < order.count, strengths[order[end]] == strengths[order[start]] { end += 1 }
            let place = (Double(start) + Double(end)) / 2 / Double(order.count)
            for index in start..<end { result[order[index]] = place }
            start = end
        }
        return result
    }
}

/// O que se imagina da mão de um adversário: um peso para cada uma das 1326 possíveis.
struct PoquerRange {
    private var total: [Double] = []
    /// Que fração do que ele pode ter cada mão bate, agora.
    private(set) var places: [Double] = []

    /// `strengths` tem uma tabela por rodada de apostas até agora.
    init(
        seat: Int, events: [PoquerRules.Event], strengths: [[Double]], known: UInt64, habits: PoquerRules.Habits, memory: Double,
        bigBlind: Int
    ) {
        // Quanto se espera de um desconhecido, mais o que se viu dele.
        func rate(_ count: Int, of tries: Int, prior: Double) -> Double { (Double(count) + memory * prior) / (Double(tries) + memory) }
        let raises = rate(habits.raised, of: habits.hands, prior: 0.2), enters = rate(habits.entered, of: habits.hands, prior: 0.42)
        let bets = rate(habits.bets, of: habits.decisions, prior: 0.4)
        var weights = PoquerCombos.masks.map { $0 & known == 0 ? 1.0 : 0 }

        for event in events where event.seat == seat && event.action != .fold {
            let table = strengths[event.street.rawValue], isPreflop = event.street == .preflop
            var active = isPreflop ? raises : bets
            // Aumentar o que já foi aumentado, ou apostar mais que o pote, pede mais.
            active = pow(active, 1 + 0.6 * Double(event.raises))
            let size = Double(event.paid) / Double(max(1, event.pot))
            if size > 1.2, !isPreflop || event.paid > 6 * bigBlind { active = pow(active, 1.4) }
            let price = Double(event.cost) / Double(max(1, event.pot))
            let passive = max(active, isPreflop ? pow(enters, 1 + 0.4 * Double(event.raises)) : min(0.95, 0.75 / (0.75 + price)))
            for index in weights.indices where weights[index] > 0 {
                let place = table[index]
                switch event.action {
                case .bet, .raise: weights[index] *= ramp(place, 1 - active, floor: 0.12 * active + 0.02)
                case .call: weights[index] *= ramp(place, 1 - passive, floor: 0.04) * (place > 1 - active ? 0.5 : 1)
                case .check: weights[index] *= place > 1 - active ? 0.5 : 1
                default: break
                }
            }
        }
        let now = strengths.last!
        var sum = 0.0
        total = weights.map { sum += $0; return sum }
        // As mãos em ordem de força, com o peso que há abaixo de cada uma.
        places = [Double](repeating: 0, count: weights.count)
        var below = 0.0
        for index in weights.indices.sorted(by: { now[$0] < now[$1] }) {
            places[index] = (below + weights[index] / 2) / sum
            below += weights[index]
        }
    }

    private func pow(_ base: Double, _ power: Double) -> Double { PoquerMath.pow(base, power) }

    /// 1 bem acima do corte, `floor` bem abaixo, e uma rampa entre os dois.
    private func ramp(_ place: Double, _ cut: Double, floor: Double) -> Double {
        max(floor, min(1, 0.5 + (place - cut) / 0.12))
    }

    /// Uma mão ao acaso, com estes pesos.
    func draw(_ random: inout SeededGenerator) -> Int {
        let target = Double(random.int(below: 1 << 30)) / Double(1 << 30) * total.last!
        var low = 0, high = total.count - 1
        while low < high {
            let middle = (low + high) / 2
            if total[middle] > target { high = middle } else { low = middle + 1 }
        }
        return low
    }
}
