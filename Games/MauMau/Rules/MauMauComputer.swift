import CardCore
import SuiteCore

/// Como um nível joga. Todos veem o mesmo; mudam a política, o cálculo e a distração.
@_spi(Tuning) public struct MauMauSkill: Sendable {
    /// Mãos possíveis sorteadas por decisão. Zero: joga só pela política.
    public var worlds: Int
    /// Usa a política inteira. Sem ela, larga a carta mais cara que servir.
    public var plans: Bool
    /// Lembra o que cada um mostrou não ter.
    public var remembers: Bool
    /// Quantos erros-padrão uma jogada precisa ter de vantagem para tomar o lugar da que a política escolheria.
    public var caution = 1.0
    /// Chance em cem de jogar qualquer coisa legal, e de esquecer o aviso.
    public var slips: Int
    public var forgets: Int

    public static func of(_ level: ComputerLevel) -> MauMauSkill {
        switch level {
        case .iniciante: MauMauSkill(worlds: 0, plans: false, remembers: false, slips: 70, forgets: 40)
        case .casual: MauMauSkill(worlds: 0, plans: false, remembers: false, slips: 40, forgets: 25)
        case .intermediario: MauMauSkill(worlds: 0, plans: false, remembers: false, slips: 15, forgets: 8)
        case .forte: MauMauSkill(worlds: 0, plans: true, remembers: false, slips: 12, forgets: 3)
        case .mestre: MauMauSkill(worlds: 800, plans: true, remembers: true, slips: 0, forgets: 0)
        }
    }
}

/// Adversário de mau-mau. Só usa o que o lugar dele vê: sorteia as mãos escondidas, joga a rodada até o fim com uma
/// política simples e fica com a jogada que deixa o melhor resultado em média.
public struct MauMauComputer: ComputerPlayer {
    public typealias Rules = MauMauRules
    private typealias Move = MauMauRules.Move

    private let skill: MauMauSkill

    public init(level: ComputerLevel) { skill = .of(level) }

    @_spi(Tuning) public init(skill: MauMauSkill) { self.skill = skill }

    public func chooseMove(
        from observation: MauMauObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> MauMauRules.Move {
        try Task.checkCancellation()
        guard observation.phase == .play else { return .nextRound }
        let world = MauMauWorld(observation)
        // Uma mesa com cartas quaisquer nos lugares escondidos: basta para saber o que é legal.
        let table = world.sample(remembering: false, random: &random)
        return announcing(try choose(table, world: world, &random), in: table, &random)
    }

    private func announcing(
        _ move: MauMauRules.Move, in table: MauMauRules.State, _ random: inout SeededGenerator
    ) -> MauMauRules.Move {
        guard case .play(let card, let suit, _) = move, MauMauRules.canAnnounce(in: table) else { return move }
        return .play(card, suit: suit, announces: !random.chance(skill.forgets, in: 100))
    }

    private func choose(
        _ table: MauMauRules.State, world: MauMauWorld, _ random: inout SeededGenerator
    ) throws -> MauMauRules.Move {
        let plays = MauMauRules.playable(in: table)
        guard !plays.isEmpty else { return MauMauRules.canDraw(in: table) ? .draw : .pass }
        if random.chance(skill.slips, in: 100) {
            let card = random.element(of: plays)!
            return .play(card, suit: card.choosesSuit ? random.element(of: Suit.allCases) : nil)
        }
        if !skill.plans {
            // A última precisa poder sair: com duas na mão, vai antes a que não pode.
            let safe = plays.filter { !table.strands($0) }
            let card = (safe.isEmpty ? plays : safe).max { ($0.cost, $0.id) < ($1.cost, $1.id) }!
            return .play(card, suit: card.choosesSuit ? table.favoriteSuit(without: card) : nil)
        }
        if skill.worlds == 0 { return table.planned() }
        return try simulate(table, plays: plays, world: world, &random)
    }

    private func simulate(
        _ table: MauMauRules.State, plays: [Card], world: MauMauWorld, _ random: inout SeededGenerator
    ) throws -> MauMauRules.Move {
        let hand = table.hands[table.turn]
        var moves: [Move] = []
        var seen: Set<Card> = []
        for card in plays {
            // Cartas iguais dos dois baralhos são a mesma jogada.
            guard seen.insert(card.isJoker ? .joker(0) : Card(card.rank!, card.suit!)).inserted else { continue }
            guard card.choosesSuit else {
                moves.append(.play(card))
                continue
            }
            let suits = Set(hand.filter { $0 != card && !$0.choosesSuit }.compactMap(\.suit))
            moves += (suits.isEmpty ? [.hearts] : Suit.allCases.filter(suits.contains)).map { .play(card, suit: $0) }
        }
        if MauMauRules.canPass(in: table) { moves.append(.pass) }
        if MauMauRules.canDraw(in: table) { moves.append(.draw) }
        guard moves.count > 1 else { return moves[0] }

        // As mesmas mãos servem a todas as jogadas, e o que se compara é a diferença para a jogada da política.
        let plan = table.planned(), base = moves.firstIndex { $0.isSame(as: plan) } ?? 0
        var sums = [Double](repeating: 0, count: moves.count), squares = sums
        for round in 0..<skill.worlds {
            if round % 4 == 0 { try Task.checkCancellation() }
            let start = world.sample(remembering: skill.remembers, random: &random)
            let values = moves.map { move in
                var state = start
                state.perform(move)
                state.playOut()
                return state.value(for: table.turn)
            }
            for index in moves.indices {
                let gain = values[index] - values[base]
                sums[index] += gain
                squares[index] += gain * gain
            }
        }
        let count = Double(skill.worlds)
        var best = base, bestGain = 0.0
        for index in moves.indices where index != base {
            let mean = sums[index] / count
            let error = (max(0, squares[index] / count - mean * mean) / count).squareRoot()
            if mean > bestGain, mean > skill.caution * error { (best, bestGain) = (index, mean) }
        }
        return moves[best]
    }
}

extension MauMauRules.Move {
    /// A mesma jogada com cartas iguais de baralhos diferentes.
    fileprivate func isSame(as other: Self) -> Bool {
        switch (self, other) {
        case (.play(let a, let suitA, _), .play(let b, let suitB, _)):
            a.rank == b.rank && a.suit == b.suit && suitA == suitB
        default: self == other
        }
    }
}

extension MauMauRules.State {
    /// Aplica uma jogada que já se sabe legal. Quem calcula nunca esquece o aviso.
    mutating func perform(_ move: MauMauRules.Move) {
        switch move {
        case .play(let card, let suit, _): play(card, suit: suit, announces: true)
        case .draw: draw()
        case .pass: pass()
        case .nextRound: break
        }
    }

    fileprivate mutating func playOut() {
        var left = 240
        while phase == .play, left > 0 {
            left -= 1
            perform(planned())
        }
    }

    /// Quanto vale o fim da rodada: vencer conta, e também o que cada um deixa de perder.
    fileprivate func value(for seat: Int) -> Double {
        let winner = result?.winner
        if options.length == .oneRound { return winner == seat ? 1 : 0 }
        let costs = result?.costs ?? hands.map { $0.reduce(0) { $0 + $1.cost } }
        let others = Double(costs.reduce(0, +) - costs[seat]) / Double(max(1, aliveCount - 1))
        return others - Double(costs[seat]) + (winner == seat ? 12 : 0)
    }

    /// Se jogar esta carta deixa na mão só uma que não pode ser a última.
    fileprivate func strands(_ card: Card) -> Bool {
        let hand = hands[turn]
        guard hand.count == 2 else { return false }
        return !options.canEnd(hand[0] == card ? hand[1] : hand[0])
    }

    func favoriteSuit(without card: Card) -> Suit {
        var weights = SIMD4<Int>(repeating: 0)
        for other in hands[turn] where other != card && !other.choosesSuit { weights[other.suit!.rawValue] += 20 + other.cost }
        return Suit(rawValue: (0..<4).max { weights[$0] < weights[$1] }!)!
    }

    /// A jogada da política: guarda valetes, ataca quem está para bater e fica no naipe mais comprido. É o que mais se
    /// repete nas simulações, então não cria vetores.
    func planned() -> MauMauRules.Move {
        let hand = hands[turn]
        let isBlocked = hand.count == 1 && !options.canEnd(hand[0])
        let first = hasDrawn && options.draw == .one ? hand.count - 1 : 0
        var lengths = SIMD4<Int>(repeating: 0)
        for card in hand where !card.choosesSuit { lengths[card.suit!.rawValue] += 1 }
        let isThreatened = hands[seat(after: turn)].count == 1, isPair = aliveCount == 2
        var isEnding = false
        for seat in hands.indices where seat != turn && isAlive(seat) && hands[seat].count <= 2 { isEnding = true }

        var best: Card?, bestScore = Int.min
        for card in hand[(isBlocked ? hand.count : first)...] where matches(card) {
            var score = card.cost
            if card.choosesSuit {
                // Um valete sempre serve: sai por último, a não ser que a rodada esteja acabando.
                score -= isEnding ? 4 : 30
            } else {
                score += 3 * lengths[card.suit!.rawValue]
                // Um sete também defende: melhor na mão, até ser preciso.
                if card.rank == .seven { score += isThreatened ? 30 : -6 }
                if options.skips(card), isThreatened || isPair { score += 30 }
                // Joga outra em seguida: ótimo com outra do naipe na mão, ruim sem nenhuma.
                if card.rank == .ace, options.ace == .again { score += lengths[card.suit!.rawValue] > 1 ? 30 : -8 }
            }
            if strands(card) { score -= 60 }
            if score > bestScore { (best, bestScore) = (card, score) }
        }
        guard let best else { return MauMauRules.canDraw(in: self) ? .draw : .pass }
        return .play(best, suit: best.choosesSuit ? favoriteSuit(without: best) : nil)
    }
}

/// As mesas possíveis para quem está em um lugar.
struct MauMauWorld {
    private let observation: MauMauObservation
    private let hidden: [Card]

    init(_ observation: MauMauObservation) {
        self.observation = observation
        let seen = Set(observation.hand + observation.pile)
        hidden = observation.options.deck.filter { !seen.contains($0) }
    }

    func sample(remembering: Bool, random: inout SeededGenerator) -> MauMauRules.State {
        let seen = observation
        var state = MauMauRules.State(
            options: seen.options, random: SeededGenerator(seed: random.next()), starter: 0, points: seen.points)
        var pool = random.shuffled(hidden)
        state.hands = seen.handCounts.map { _ in [] }
        state.hands[seen.seat] = seen.hand
        // Primeiro quem tem restrições, para as cartas que servem não acabarem.
        let others = seen.handCounts.indices.filter { $0 != seen.seat }
        for seat in others {
            let count = seen.handCounts[seat]
            if remembering, let lack = seen.lacks[seat] {
                var known = max(0, count - lack.drawnSince)
                var index = pool.count - 1
                while known > 0, index >= 0 {
                    let card = pool[index]
                    if !seen.options.fits(card, on: lack.rank, suit: lack.suit) {
                        state.hands[seat].append(card)
                        pool.swapAt(index, pool.count - 1)
                        pool.removeLast()
                        known -= 1
                    }
                    index -= 1
                }
            }
        }
        for seat in others {
            let missing = seen.handCounts[seat] - state.hands[seat].count
            state.hands[seat] += pool.suffix(missing)
            pool.removeLast(missing)
        }
        state.stock = pool
        state.pile = seen.pile
        state.suit = seen.suit
        state.pending = seen.pending
        state.hasDrawn = seen.hasDrawn
        state.turn = seen.turn
        state.direction = seen.direction
        state.lacks = seen.lacks
        return state
    }
}
