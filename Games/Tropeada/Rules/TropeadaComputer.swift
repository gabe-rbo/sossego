import Darwin
import PlayoutKit
import SuiteCore

/// Pesos da estimativa, em pontos.
struct TropeadaTaste: Sendable {
    /// Uma carta qualquer, uma que o plano pede, e cada repetida quando o plano aceita qualquer carga.
    var card: Float = 0.68
    var needed: Float = 1.65
    var repeated: Float = 0.33
    /// A madrinha, tirada do monte ou pega aberta.
    var lead: Float = 1.32
    var openLead: Float = 0.51
    /// Abrir uma trilha do plano, e a pressa se um rival já chegou perto.
    var planned: Float = 5.77
    var urgency: Float = 0.8
    /// Gastar uma madrinha, ou uma carta que o plano pede em outra trilha.
    var wasteLead: Float = 0.7
    var wasteCard: Float = 0.8
    /// Trilhas fora do plano: o preço das cartas e o interesse quando não há mais plano.
    var price: Float = 1.42
    var free: Float = 1.71
    /// Pedir encomendas novas quando já cumpriu todas.
    var ask: Float = 3.4
    /// Ao escolher encomendas: o preço de cada mula a mais e o risco de um plano comprido demais.
    var mule: Float = 0.49
    var risk: Float = 1.7
    var reach: Float = 0.62
}

/// A Tropeada vista pela busca. O que o jogador não vê é sorteado a cada simulação.
struct TropeadaPosition: PlayoutGame {
    typealias Move = TropeadaRules.Move

    var table: TropeadaTable
    let hasTrailBonus: Bool
    let taste: TropeadaTaste
    /// Cartas que podem estar no monte; antes de imaginar, também as das mãos alheias.
    private var pool: Load
    private var orderPool: [Int]
    /// O plano de cada lugar, refeito quando perde uma trilha ou ganha encomendas.
    private var plans: [TropeadaPlan?]
    /// Nas partidas simuladas os planos saem mais depressa.
    private var isSimulated = false

    init(table: TropeadaTable, hasTrailBonus: Bool, taste: TropeadaTaste = .init()) {
        self.table = table
        self.taste = taste
        self.hasTrailBonus = hasTrailBonus
        var pool = TropeadaTable.deck - table.discard
        for case let card? in table.market { pool[card] -= 1 }
        var known = Set<Int>()
        for player in table.players {
            if let hand = player.hand { pool = pool - hand }
            known.formUnion(player.orders ?? [])
        }
        if case let .choosing(offer?, _, _) = table.phase { known.formUnion(offer) }
        self.pool = pool
        orderPool = TropeadaMap.orders.indices.filter { !known.contains($0) }
        plans = Array(repeating: nil, count: table.players.count)
        plan(table.turn)
    }

    var mover: Int? { table.isOver ? nil : table.turn }

    mutating func imagine(_ dice: inout PlayoutDice) {
        // Primeiro sai o que a mesa sabe que cada um tem; o resto é sorteio.
        for seat in table.players.indices where table.players[seat].hand == nil { pool = pool - table.players[seat].shown }
        for seat in table.players.indices where table.players[seat].hand == nil {
            var hand = table.players[seat].shown
            for _ in 0..<table.players[seat].handCount - hand.total { hand[drawCard(&dice)!] += 1 }
            table.players[seat].hand = hand
        }
        for seat in table.players.indices where table.players[seat].orders == nil {
            var orders: [Int] = []
            for _ in 0..<table.players[seat].orderCount where !orderPool.isEmpty {
                // De duas possíveis, fica com a que as trilhas dele já cumprem.
                let a = dice.int(below: orderPool.count), b = dice.int(below: orderPool.count)
                orders.append(orderPool.remove(at: table.isDone(orderPool[b], by: seat) ? b : a))
            }
            table.players[seat].orders = orders
        }
    }

    private mutating func drawCard(_ dice: inout PlayoutDice) -> Int? {
        if pool.isEmpty {
            pool = table.discard
            table.discard = Load()
        }
        let total = pool.total
        guard total > 0 else { return nil }
        var index = dice.int(below: total)
        for kind in 0...Load.lead {
            index -= pool[kind]
            if index < 0 {
                pool[kind] -= 1
                return kind
            }
        }
        return nil
    }

    // MARK: Jogada

    mutating func play(_ move: Move, _ dice: inout PlayoutDice) {
        let seat = table.turn
        table.passes = move == .pass ? table.passes + 1 : 0
        switch move {
        case .drawDeck:
            if let card = drawCard(&dice) { gain(card, seat) }
            refill(&dice)
            finishDraw(isWholeTurn: false)
        case .drawOpen(let slot):
            let card = table.market[slot]!
            table.market[slot] = nil
            gain(card, seat)
            refill(&dice)
            finishDraw(isWholeTurn: card == Load.lead)
        case let .open(trail, payment):
            table.pay(trail, payment)
            for other in plans.indices {
                guard let index = plans[other]?.trails.firstIndex(of: trail) else { continue }
                if other == seat {
                    plans[other]!.trails.remove(at: index)
                    plans[other]!.length -= TropeadaMap.trails[trail].length
                } else {
                    plans[other] = nil
                }
            }
            // A trilha gêmea pode ter fechado, e uma fora do plano pode tê-lo encurtado ou deixado sem mulas.
            if let twin = TropeadaMap.trails[trail].twin {
                for other in plans.indices where plans[other]?.trails.contains(twin) == true { plans[other] = nil }
            }
            if let plan = plans[seat], plan.length > table.players[seat].mules { plans[seat] = nil }
            refill(&dice)
            table.endTurn()
        case .askOrders:
            var offer: [Int] = []
            for _ in 0..<min(3, table.orderDeckCount, orderPool.count) {
                offer.append(orderPool.remove(at: dice.int(below: orderPool.count)))
            }
            table.orderDeckCount -= offer.count
            if offer.isEmpty { table.endTurn() } else { table.phase = .choosing(offer: offer.sorted(), count: offer.count, keep: 1) }
        case .keep(let orders):
            guard case let .choosing(offer?, _, _) = table.phase else { return }
            let back = offer.filter { !orders.contains($0) }
            orderPool += back
            table.orderDeckCount += back.count
            table.players[seat].orders! += orders
            table.players[seat].orderCount += orders.count
            plans[seat] = nil
            table.endTurn()
        case .pass:
            table.endTurn()
        }
        if !table.isOver, plans[table.turn] == nil { plan(table.turn) }
    }

    private mutating func plan(_ seat: Int) {
        plans[seat] = TropeadaPlan.make(table, seat: seat, orders: table.players[seat].orders ?? [], isQuick: isSimulated)
    }

    private mutating func gain(_ card: Int, _ seat: Int) {
        table.players[seat].hand![card] += 1
        table.players[seat].handCount += 1
    }

    private mutating func refill(_ dice: inout PlayoutDice) {
        for slot in 0..<5 where table.market[slot] == nil { table.market[slot] = drawCard(&dice) }
        table.deckCount = pool.total
    }

    private mutating func finishDraw(isWholeTurn: Bool) {
        if isWholeTurn || table.phase == .secondDraw { return table.endTurn() }
        table.phase = .secondDraw
        if !table.canDrawDeck, !(0..<5).contains(where: { table.canDraw(open: $0) }) { table.endTurn() }
    }

    // MARK: Estimativa, em pontos

    func forEachMove(_ body: (Move, Float) -> Void) {
        forEachScored { move, score in body(move, expf(max(-6, min(score, 14)) * 0.45)) }
    }

    func forEachScored(_ body: (Move, Float) -> Void) {
        let seat = table.turn, player = table.players[seat]
        if case let .choosing(offer?, _, keep) = table.phase { return scoreOrders(offer, keep, body) }
        let hand = player.hand!, plan = plans[seat] ?? TropeadaPlan(), left = table.turnsLeft

        // Quanto falta de cada carga para as trilhas do plano.
        var asked = InlineArray<6, Int>(repeating: 0), wild = 0
        for trail in plan.trails {
            if let cargo = TropeadaMap.trails[trail].cargo {
                asked[cargo] += TropeadaMap.trails[trail].length
            } else {
                wild = max(wild, TropeadaMap.trails[trail].length)
            }
        }
        var worth = InlineArray<7, Float>(repeating: 0), average: Float = 0
        let isEnding = left != nil
        for cargo in 0..<6 {
            var value = taste.card
            if asked[cargo] > hand[cargo] {
                value += taste.needed
            } else if plan.trails.isEmpty || wild > 0 {
                // Cargas repetidas abrem trilhas longas de qualquer cor.
                value += taste.repeated * Float(min(5, hand[cargo]))
            }
            worth[cargo] = isEnding ? value * 0.4 : value
            average += worth[cargo]
        }
        worth[6] = isEnding ? taste.lead * 0.4 : taste.lead
        average = average / 6 * 0.88 + worth[6] * 0.12

        if table.canDrawDeck { body(.drawDeck, table.phase == .turn ? 2 * average : average) }
        var seen: UInt8 = 0
        for slot in 0..<5 {
            guard let card = table.market[slot], table.canDraw(open: slot), seen & 1 << UInt8(card) == 0 else { continue }
            seen |= 1 << UInt8(card)
            let next = table.phase == .turn && card != Load.lead ? average * 1.1 : 0
            body(.drawOpen(slot), worth[card] + next + (card == Load.lead ? taste.openLead : 0))
        }
        guard table.phase == .turn else { return }

        let spare = player.mules - plan.length
        for trail in TropeadaMap.trails.indices where table.isOpen(trail) {
            let info = TropeadaMap.trails[trail], length = info.length
            guard length <= player.mules else { continue }
            let isPlanned = plan.trails.contains(trail)
            // Fora do plano só com mulas de sobra.
            guard isPlanned || length <= spare || isEnding else { continue }
            var cargo = info.cargo ?? 0
            if info.cargo == nil {
                var most = -Float.infinity
                for option in 0..<6 {
                    let extra = Float(min(hand[option], length)) - 0.6 * Float(min(asked[option], hand[option]))
                    if extra > most { (cargo, most) = (option, extra) }
                }
            }
            let paid = min(length, hand[cargo]), leads = length - paid
            guard leads <= hand[Load.lead] else { continue }
            var payment = Load()
            payment[cargo] = paid
            payment[Load.lead] = leads
            var score = Float(TropeadaMap.trailPoints[length])
            if isPlanned {
                score += taste.planned - taste.wasteLead * Float(leads)
                if info.cargo == nil { score -= taste.wasteCard * Float(max(0, asked[cargo] - hand[cargo] + paid)) }
                // Pressa se um rival já chegou perto.
                for town in [info.from, info.to] {
                    if TropeadaMap.trailsByTown[town].contains(where: { table.owners[$0] != nil && table.owners[$0] != seat }) { score += taste.urgency }
                }
                if isEnding, plan.trails.count == 1 { score += 12 }
            } else {
                score -= isEnding ? 0 : taste.price * (Float(paid) + 2 * Float(leads)) + taste.wasteCard * Float(min(paid, asked[cargo]))
                if !isEnding { score += plan.trails.isEmpty ? taste.free : 0.5 }
            }
            body(.open(trail, payment), score)
        }
        if table.canAskOrders {
            var fewest = 99
            for other in table.players { fewest = min(fewest, other.mules) }
            let hasTime = !isEnding && fewest >= 9 && player.mules >= 10
            body(.askOrders, plan.trails.isEmpty && hasTime ? taste.ask : -4)
        }
        if table.mustPass { body(.pass, 0) }
    }

    /// Cada conjunto de encomendas possível, pelo que rende e pelo que custa a mais em mulas.
    private func scoreOrders(_ offer: [Int], _ keep: Int, _ body: (Move, Float) -> Void) {
        let seat = table.turn, mine = table.players[seat].orders ?? []
        let before = plans[seat]?.length ?? 0
        var fewest = 99
        for player in table.players { fewest = min(fewest, player.mules) }
        for mask in 1..<1 << offer.count where mask.nonzeroBitCount >= keep {
            let kept = offer.indices.filter { mask & 1 << $0 != 0 }.map { offer[$0] }
            let plan = TropeadaPlan.make(table, seat: seat, orders: mine + kept, isQuick: isSimulated)
            var score: Float = 0
            for order in kept {
                let points = Float(TropeadaMap.orders[order].points)
                score += plan.dropped.contains(order) ? -points : points
            }
            score -= taste.mule * Float(max(0, plan.length - before))
            // Um plano que gasta quase todas as mulas do mais adiantado é arriscado.
            score -= taste.risk * max(0, Float(plan.length) - taste.reach * Float(fewest))
            body(.keep(kept), score)
        }
    }

    func quickMove(_ dice: inout PlayoutDice, noise: Float) -> Move? {
        var best: Move?, bestScore = -Float.infinity
        forEachScored { move, score in
            let score = score + dice.unit() * noise
            if score > bestScore { (best, bestScore) = (move, score) }
        }
        return best
    }

    // MARK: Avaliação

    /// Vezes de jogar simuladas antes de avaliar.
    static let horizon = 220

    mutating func finish(_ dice: inout PlayoutDice) -> Values {
        isSimulated = true
        for _ in 0..<Self.horizon {
            guard !table.isOver, let move = quickMove(&dice, noise: 1) else { break }
            play(move, &dice)
        }
        var totals = Values(repeating: 0), values = Values(repeating: 0)
        for (seat, score) in table.scores(hasTrailBonus: hasTrailBonus).enumerated() { totals[seat] = Float(score.total) }
        for seat in table.players.indices {
            var rival = -Float.infinity
            for other in table.players.indices where other != seat { rival = max(rival, totals[other]) }
            let lead = totals[seat] - rival, soft = 1 / (1 + expf(-lead / 14))
            values[seat] = 0.6 * (lead > 0 ? 1 : lead == 0 ? 0.5 : 0) + 0.4 * soft
        }
        return values
    }
}

/// Adversário da Tropeada. Só usa o que o lugar dele vê; mãos, montes e encomendas dos outros ele imagina.
public struct TropeadaComputer: ComputerPlayer {
    public typealias Rules = TropeadaRules

    enum Skill {
        /// Escolhe pela estimativa, somando a cada jogada um acaso de até tantos pontos.
        case glance(noise: Float)
        case search(playouts: Int, trees: Int)

        static func of(_ level: ComputerLevel) -> Skill {
            switch level {
            case .iniciante: .glance(noise: 40)
            case .casual: .glance(noise: 12)
            case .intermediario: .glance(noise: 3)
            case .forte: .search(playouts: 200, trees: 1)
            case .mestre: .search(playouts: 1200, trees: 4)
            }
        }
    }

    public let level: ComputerLevel
    public let hasTrailBonus: Bool
    var skill: Skill
    var taste = TropeadaTaste()
    /// Trava de segurança: num Mac ocupado, responde com o que já simulou.
    var limit: Duration = .seconds(2)

    public init(level: ComputerLevel, hasTrailBonus: Bool = true) {
        self.level = level
        self.hasTrailBonus = hasTrailBonus
        skill = .of(level)
    }

    public func chooseMove(from table: TropeadaTable, seat: Seat, random: inout SeededGenerator) throws -> TropeadaRules.Move {
        try Task.checkCancellation()
        let root = TropeadaPosition(table: table, hasTrailBonus: hasTrailBonus, taste: taste)
        switch skill {
        case .glance(let noise):
            var dice = PlayoutDice(seed: random.next())
            return root.quickMove(&dice, noise: noise)!
        case let .search(playouts, trees):
            // A ordem em que as jogadas são geradas decide os empates.
            var order: [TropeadaRules.Move: Int] = [:]
            root.forEachMove { move, _ in order[move] = order.count }
            if order.count == 1 { return order.first!.key }
            let results = try PlayoutSearch.vote(
                root: root, settings: .init(playouts: playouts, width: 14), trees: trees, limit: limit, random: &random
            ) { order[$0]! < order[$1]! }
            return results[0].move
        }
    }
}
