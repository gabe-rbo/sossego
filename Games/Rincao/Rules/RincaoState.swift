import SuiteCore

/// A posição completa, com o que ninguém vê.
public struct RincaoState: Codable, Equatable, Sendable {
    public internal(set) var table: RincaoTable
    var hands: [Goods]
    var cards: [Cards]
    /// Cartas compradas nesta vez, que ainda não podem ser jogadas.
    var fresh = Cards()
    /// A última é a próxima a sair.
    var deck: [Card]
    var bag: [Int8] = []
    var dice: SeededGenerator
    var theft: SeededGenerator
    /// Quem levou o quê no último furto. Só os dois sabem.
    var lastTheft: Theft?
    /// O que cada um pode saber da mão dos outros: `estimates[quem olha][de quem]`. Em uma sala, só a linha de quem olha
    /// vai para o outro Mac, e as outras vão vazias.
    var estimates: [[SIMD8<Float>]]

    public struct Theft: Codable, Equatable, Sendable {
        public var by: Int, from: Int, good: Good
    }

    var turn: Int { table.turn }

    // MARK: O que um lugar sabe

    public func hand(of seat: Int) -> Goods { hands[seat] }
    public func cards(of seat: Int) -> Cards { cards[seat] }
    /// Os pontos de verdade, com as festas escondidas.
    public func fullPoints(_ seat: Int) -> Int { table.points(seat) + cards[seat][.feast] }

    // MARK: Bens

    /// Soma e tira bens à vista de todos.
    mutating func change(_ seat: Int, by delta: Goods) {
        hands[seat] += delta
        table.handSizes[seat] += delta.total
        guard table.keepsNews else { return }
        for watcher in table.seats where watcher != seat && !estimates[watcher].isEmpty {
            estimates[watcher][seat] = Self.settle(estimates[watcher][seat] + delta.floats, total: table.handSizes[seat])
        }
        if !estimates[seat].isEmpty { estimates[seat][seat] = hands[seat].floats }
    }

    /// Quem gastou algo que não se sabia que tinha mostra que a conta estava errada em outro bem.
    static func settle(_ guess: SIMD8<Float>, total: Int) -> SIMD8<Float> {
        guard total > 0 else { return .zero }
        let positive = pointwiseMax(guess, .zero)
        let sum = positive.sum()
        guard sum > 0.001 else {
            let even = Float(total) / 5
            return SIMD8(even, even, even, even, even, 0, 0, 0)
        }
        return abs(sum - Float(total)) < 0.0001 ? positive : positive * (Float(total) / sum)
    }

    mutating func pay(_ seat: Int, _ price: Goods) {
        change(seat, by: Goods() - price)
        table.bank += price
    }

    mutating func receive(_ seat: Int, _ goods: Goods) {
        change(seat, by: goods)
        table.bank -= goods
    }

    /// Um bem ao acaso muda de mão, e só os dois envolvidos veem qual.
    mutating func steal(from victim: Int) {
        let hand = hands[victim], thief = turn
        guard hand.total > 0 else { return }
        var pick = theft.int(below: hand.total)
        let good = Good.allCases.first { good in
            pick -= hand[good]
            return pick < 0
        }!
        let taken = Goods([good: 1])
        hands[victim] -= taken
        hands[thief] += taken
        table.handSizes[victim] -= 1
        table.handSizes[thief] += 1
        guard table.keepsNews else { return }
        lastTheft = Theft(by: thief, from: victim, good: good)
        table.tell(.stole(thief, from: victim))
        for watcher in table.seats where !estimates[watcher].isEmpty {
            var row = estimates[watcher]
            let knows = watcher == thief || watcher == victim
            let share = knows ? taken.floats : row[victim] / max(1, row[victim].sum())
            row[victim] = Self.settle(row[victim] - share, total: table.handSizes[victim])
            row[thief] = Self.settle(row[thief] + share, total: table.handSizes[thief])
            row[watcher] = hands[watcher].floats
            estimates[watcher] = row
        }
    }

    // MARK: Dados

    mutating func roll() -> (Int, Int) {
        guard table.options.evenDice else { return (dice.int(below: 6) + 1, dice.int(below: 6) + 1) }
        // Os seis últimos nunca saem, para ninguém saber de cor o que falta.
        if bag.count <= 6 {
            bag = (0..<36).map(Int8.init)
            dice.shuffle(&bag)
        }
        let pair = Int(bag.removeLast())
        return (pair / 6 + 1, pair % 6 + 1)
    }

    mutating func produce(_ number: Int) {
        let terrain = table.terrain
        var due = [Goods](repeating: Goods(), count: table.options.players)
        var all = Goods()
        for tile in table.numbers.indices where table.numbers[tile] == number && tile != table.saci {
            guard let good = table.lands[tile] else { continue }
            let ring = terrain.cornersOfTile[tile]
            for index in 0..<6 where table.buildings[ring[index]] >= 0 {
                let building = Int(table.buildings[ring[index]])
                due[building / 2][good] += 1 + building % 2
                all[good] += 1 + building % 2
            }
        }
        // Se falta para mais de um, ninguém leva. Se falta para um só, ele leva o que houver.
        for good in Good.allCases where all[good] > table.bank[good] {
            let takers = table.seats.filter { due[$0][good] > 0 }
            for seat in takers { due[seat][good] = takers.count == 1 ? table.bank[good] : 0 }
            table.tell(.shortage(good))
        }
        for seat in table.seats where !due[seat].isEmpty {
            receive(seat, due[seat])
            table.tell(.gained(seat, due[seat]))
        }
    }

    /// O que cabe a quem funda o segundo rancho.
    mutating func firstHarvest(_ seat: Int, at corner: Int) {
        var goods = Goods()
        let around = table.terrain.tilesOfCorner[corner]
        for slot in 0..<3 where around[slot] >= 0 {
            if let good = table.lands[around[slot]] { goods[good] += 1 }
        }
        guard !goods.isEmpty else { return }
        receive(seat, goods)
        table.tell(.gained(seat, goods))
    }
}
