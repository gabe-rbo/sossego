import SuiteCore

public enum RincaoMove: Codable, Hashable, Sendable {
    /// Um rancho neste canto, na fundação ou pagando.
    case found(Int)
    /// Uma estrada nesta beira, na fundação, de graça ou pagando.
    case pave(Int)
    /// O rancho deste canto vira vila.
    case upgrade(Int)
    case roll
    case discard(Goods)
    case haunt(tile: Int, victim: Int?)
    case buyCard
    case playSieve
    case playRoadwork
    case playPlenty(Good, Good)
    case playBroker(Good)
    /// Troca com o armazém, pela melhor taxa que o jogador tem.
    case exchange(give: Good, take: Good)
    case offer(Offer)
    case reply(Reply)
    /// Fecha a troca com um dos que toparam.
    case settle(with: Int)
    /// Desiste da proposta ou das estradas grátis que faltam.
    case withdraw
    case endTurn
}

public enum RincaoRules: MultiplayerRules {
    public typealias Options = RincaoOptions
    public typealias State = RincaoState
    public typealias Move = RincaoMove

    public static let rulesVersion = 1
    public static let defaultOptions = RincaoOptions.classic

    /// O que um lugar vê: a mesa, a própria mão e o que dá para deduzir das outras.
    public struct Observation: Equatable, Sendable {
        public let seat: Int
        public let table: RincaoTable
        public let hand: Goods
        public let cards: Cards
        public let fresh: Cards
        /// O bem que mudou de mão no último furto, se este lugar participou.
        public let lastTheft: RincaoState.Theft?
        /// Quantos de cada bem se espera em cada mão, contando o que todos viram.
        let estimates: [SIMD8<Float>]
    }

    public static func observation(of state: State, for seat: Seat) -> Observation {
        let me = seat.index
        let theft = state.lastTheft.flatMap { $0.by == me || $0.from == me ? $0 : nil }
        return Observation(
            seat: me, table: state.table, hand: state.hands[me], cards: state.cards[me],
            fresh: state.turn == me ? state.fresh : Cards(), lastTheft: theft, estimates: state.estimates[me])
    }

    public static func seatToMove(in state: State) -> Seat? { state.table.decider.map(Seat.init) }

    public static func status(of state: State) -> GameStatus {
        if case .over(let winner) = state.table.phase { .finished(.won(by: [Seat(winner)])) } else { .playing }
    }

    /// Dados, cartas, furtos e respostas mostram algo novo. Construir e trocar com o armazém dá para desfazer.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        switch move {
        case .found, .pave, .upgrade, .exchange, .playSieve, .playRoadwork, .playPlenty, .offer, .settle, .withdraw, .endTurn:
            // O segundo rancho dá bens, mas todos sabem quais.
            false
        case .haunt(_, let victim): victim != nil
        case .roll, .discard, .buyCard, .playBroker, .reply: true
        }
    }

    // MARK: Começo

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        guard options.isValid else { throw RincaoError.badOptions }
        var random = SeededGenerator(seed: seed)
        let terrain = options.map.terrain
        var lands: [Good?] = [nil]
        for (good, count) in [(Good.wood, 4), (.corn, 4), (.milk, 4), (.clay, 3), (.stone, 3)] {
            lands += Array(repeating: good, count: count)
        }
        random.shuffle(&lands)
        let numbers = try spread(terrain, bare: lands.firstIndex(of: nil)!, strictly: options.spreadsNumbers, &random)

        // Nove portos na margem, com folga entre eles.
        var kinds: [Good?] = Good.allCases + [nil, nil, nil, nil]
        random.shuffle(&kinds)
        let shift = random.int(below: terrain.shore.count)
        let ports = kinds.enumerated().map { index, good in
            Harbor(edge: terrain.shore[(shift + index * terrain.shore.count / kinds.count) % terrain.shore.count], good: good)
        }
        let table = RincaoTable(options: options, lands: lands, numbers: numbers, ports: ports, first: random.int(below: options.players))
        var deck = Card.allCases.flatMap { Array(repeating: $0, count: $0.copies) }
        random.shuffle(&deck)
        return State(
            table: table, hands: Array(repeating: Goods(), count: options.players),
            cards: Array(repeating: Cards(), count: options.players), deck: deck,
            dice: SeededGenerator(seed: random.next()), theft: SeededGenerator(seed: random.next()),
            estimates: Array(repeating: Array(repeating: .zero, count: options.players), count: options.players))
    }

    /// Distribui os números. Espalhados: 6 e 8 nunca se tocam, nem dois números iguais.
    private static func spread(
        _ terrain: Terrain, bare: Int, strictly: Bool, _ random: inout SeededGenerator
    ) throws -> [Int] {
        var pool = [2, 3, 3, 4, 4, 5, 5, 6, 6, 8, 8, 9, 9, 10, 10, 11, 11, 12]
        let tiles = terrain.tiles.indices
        let pairs = tiles.flatMap { a in tiles.filter { $0 > a && terrain.areNeighbors(a, $0) }.map { (a, $0) } }
        while true {
            try Task.checkCancellation()
            random.shuffle(&pool)
            var numbers = pool
            numbers.insert(0, at: bare)
            let isFine = pairs.allSatisfy { a, b in
                numbers[a] != numbers[b] && !([6, 8].contains(numbers[a]) && [6, 8].contains(numbers[b]))
            }
            if isFine || !strictly { return numbers }
        }
    }

    // MARK: Jogadas

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        return next.play(move) ? next : nil
    }

    /// Todas as jogadas legais. As trocas entre pessoas são infinitas: aqui entram só as de um por um.
    public static func legalMoves(in state: State) -> [Move] {
        let table = state.table
        guard let seat = table.decider else { return [] }
        let hand = state.hands[seat]
        switch table.phase {
        case .over: return []
        case .foundRanch: return table.buildings.indices.filter(table.isOpen).map { .found($0) }
        case .foundRoad(let corner): return foundingRoads(table, from: corner).map { .pave($0) }
        case .roll: return [.roll] + playable(state)
        case .discard(let owed): return discards(hand, owed[seat]).map { .discard($0) }
        case .haunt:
            return table.hauntable.flatMap { tile -> [Move] in
                let victims = table.victims(at: tile)
                return victims.isEmpty ? [.haunt(tile: tile, victim: nil)] : victims.map { .haunt(tile: tile, victim: $0) }
            }
        case .freeRoads: return table.roadSpots(seat).map { .pave($0) } + [.withdraw]
        case .answer(let offer, _): return (hand.contains(offer.take) ? [.reply(.yes)] : []) + [.reply(.no)]
        case .choose(_, let replies):
            return table.seats.filter { canSettle(state, with: $0, replies) }.map { .settle(with: $0) } + [.withdraw]
        case .main:
            var moves: [Move] = [.endTurn] + playable(state)
            if hand.contains(Price.road) { moves += table.roadSpots(seat).map { .pave($0) } }
            if hand.contains(Price.ranch) { moves += table.ranchSpots(seat).map { .found($0) } }
            if hand.contains(Price.town) { moves += table.townSpots(seat).map { .upgrade($0) } }
            if hand.contains(Price.card), table.deckCount > 0 { moves.append(.buyCard) }
            for give in Good.allCases where hand[give] >= table.rate(seat, give) {
                moves += Good.allCases.filter { $0 != give && table.bank[$0] > 0 }.map { .exchange(give: give, take: $0) }
            }
            if table.options.tradesWithPeople, table.offers.count < Supply.offers {
                for give in Good.allCases where hand[give] > 0 {
                    for take in Good.allCases where take != give {
                        let offer = Offer(give: Goods([give: 1]), take: Goods([take: 1]))
                        if !table.offers.contains(offer) { moves.append(.offer(offer)) }
                    }
                }
            }
            return moves
        }
    }

    static func foundingRoads(_ table: RincaoTable, from corner: Int) -> [Int] {
        let edges = table.terrain.edgesOfCorner[corner]
        return (0..<3).map { edges[$0] }.filter { $0 >= 0 && table.roads[$0] < 0 }
    }

    static func canSettle(_ state: State, with seat: Int, _ replies: [Reply?]) -> Bool {
        guard case .choose(let offer, _) = state.table.phase, seat != state.turn else { return false }
        switch replies[seat] {
        case .yes: return state.hands[state.turn].contains(offer.give) && state.hands[seat].contains(offer.take)
        case .counter(let terms): return state.hands[state.turn].contains(terms.give) && state.hands[seat].contains(terms.take)
        case .no, nil: return false
        }
    }

    /// Cartas que podem ser jogadas agora: uma por vez, e nenhuma comprada nesta vez.
    static func playable(_ state: State) -> [Move] {
        let table = state.table, seat = state.turn
        guard !table.hasPlayedCard else { return [] }
        let ready = state.cards[seat] - state.fresh
        var moves: [Move] = []
        if ready[.sieve] > 0 { moves.append(.playSieve) }
        if ready[.roadwork] > 0, !table.roadSpots(seat).isEmpty { moves.append(.playRoadwork) }
        if ready[.plenty] > 0 {
            for a in Good.allCases {
                for b in Good.allCases where b.rawValue >= a.rawValue && table.bank.contains(Goods([a: 1]) + Goods([b: 1])) {
                    moves.append(.playPlenty(a, b))
                }
            }
        }
        if ready[.broker] > 0 { moves += Good.allCases.map { .playBroker($0) } }
        return moves
    }

    /// Todas as formas de entregar `count` bens.
    static func discards(_ hand: Goods, _ count: Int) -> [Goods] {
        var found: [Goods] = []
        func fill(_ index: Int, _ left: Int, _ chosen: Goods) {
            guard index < 5 else {
                if left == 0 { found.append(chosen) }
                return
            }
            let good = Good(rawValue: index)!
            for amount in 0...min(left, hand[good]) {
                var next = chosen
                next[good] = amount
                fill(index + 1, left - amount, next)
            }
        }
        fill(0, count, Goods())
        return found
    }
}

public enum RincaoError: Error { case badOptions }

extension RincaoState {
    /// Faz a jogada se for legal. Se não for, devolve `false` e a posição pode ter mudado: use uma cópia.
    mutating func play(_ move: RincaoMove) -> Bool {
        let seat = turn
        switch (table.phase, move) {
        case (.foundRanch, .found(let corner)):
            guard table.buildings.indices.contains(corner), table.isOpen(corner) else { return false }
            table.putRanch(seat, corner)
            table.tell(.built(seat, .ranch))
            if table.ranchCount[seat] == 2 { firstHarvest(seat, at: corner) }
            table.phase = .foundRoad(from: corner)

        case (.foundRoad(let corner), .pave(let edge)):
            guard RincaoRules.foundingRoads(table, from: corner).contains(edge) else { return false }
            table.putRoad(seat, edge)
            table.tell(.built(seat, .road))
            nextFounder()

        case (.roll, .roll):
            rollDice()

        case (.discard(var owed), .discard(let goods)):
            guard let loser = table.decider, goods.total == owed[loser], !goods.hasNegative, hands[loser].contains(goods) else { return false }
            pay(loser, goods)
            table.tell(.lost(loser, goods))
            owed[loser] = 0
            table.phase = owed.allSatisfy { $0 == 0 } ? .haunt : .discard(owed)

        case (.haunt, .haunt(let tile, let victim)):
            guard table.hauntable.contains(tile) else { return false }
            let victims = table.victims(at: tile)
            guard victim.map(victims.contains) ?? victims.isEmpty else { return false }
            table.saci = tile
            table.tell(.moved(seat, tile: tile))
            if let victim { steal(from: victim) }
            table.phase = table.hasRolled ? .main : .roll

        case (.main, .pave(let edge)), (.freeRoads, .pave(let edge)):
            guard table.roads.indices.contains(edge), table.canPave(seat, edge) else { return false }
            if case .freeRoads(let left) = table.phase {
                table.putRoad(seat, edge)
                table.phase = left > 1 && !table.roadSpots(seat).isEmpty ? .freeRoads(left - 1) : (table.hasRolled ? .main : .roll)
            } else {
                guard hands[seat].contains(Price.road) else { return false }
                pay(seat, Price.road)
                table.putRoad(seat, edge)
            }
            table.tell(.built(seat, .road))

        case (.freeRoads, .withdraw):
            table.phase = table.hasRolled ? .main : .roll

        case (.main, .found(let corner)):
            guard table.buildings.indices.contains(corner), table.isOpen(corner), table.hasRoad(seat, at: corner),
                  table.ranchCount[seat] < Supply.ranches, hands[seat].contains(Price.ranch) else { return false }
            pay(seat, Price.ranch)
            table.putRanch(seat, corner)
            table.tell(.built(seat, .ranch))

        case (.main, .upgrade(let corner)):
            guard table.buildings.indices.contains(corner), Int(table.buildings[corner]) == 2 * seat,
                  table.townCount[seat] < Supply.towns, hands[seat].contains(Price.town) else { return false }
            pay(seat, Price.town)
            table.putTown(seat, corner)
            table.tell(.built(seat, .town))

        case (.main, .buyCard):
            guard hands[seat].contains(Price.card), let card = deck.popLast() else { return false }
            pay(seat, Price.card)
            cards[seat][card] += 1
            fresh[card] += 1
            table.cardCounts[seat] += 1
            table.deckCount -= 1
            table.tell(.boughtCard(seat))

        case (.main, .exchange(let give, let take)):
            let price = Goods([give: table.rate(seat, give)]), gain = Goods([take: 1])
            guard give != take, hands[seat].contains(price), table.bank.contains(gain) else { return false }
            pay(seat, price)
            receive(seat, gain)
            table.tell(.exchanged(seat, Offer(give: price, take: gain)))

        case (.roll, .playSieve), (.main, .playSieve):
            guard spend(.sieve) else { return false }
            table.addSieve(seat)
            table.phase = .haunt

        case (.roll, .playRoadwork), (.main, .playRoadwork):
            guard !table.roadSpots(seat).isEmpty, spend(.roadwork) else { return false }
            table.phase = .freeRoads(2)

        case (.roll, .playPlenty(let a, let b)), (.main, .playPlenty(let a, let b)):
            let goods = Goods([a: 1]) + Goods([b: 1])
            guard table.bank.contains(goods), spend(.plenty) else { return false }
            receive(seat, goods)
            table.tell(.tookFromStore(seat, goods))

        case (.roll, .playBroker(let good)), (.main, .playBroker(let good)):
            guard spend(.broker) else { return false }
            var all = Goods()
            for other in table.seats where other != seat && hands[other][good] > 0 {
                let part = Goods([good: hands[other][good]])
                change(other, by: Goods() - part)
                all += part
            }
            // Quem não entregou nada mostrou que não tinha.
            if table.keepsNews {
                for watcher in table.seats where !estimates[watcher].isEmpty {
                    for other in table.seats where other != seat && other != watcher {
                        var guess = estimates[watcher][other]
                        guess[good.rawValue] = 0
                        estimates[watcher][other] = Self.settle(guess, total: table.handSizes[other])
                    }
                }
            }
            change(seat, by: all)
            table.tell(.tookAll(seat, good, all.total))

        case (.main, .offer(let offer)):
            guard table.options.tradesWithPeople, table.offers.count < Supply.offers, offer.isSensible,
                  hands[seat].contains(offer.give), !table.offers.contains(offer) else { return false }
            table.offers.append(offer)
            table.tell(.offered(seat, offer))
            table.phase = .answer(offer, Array(repeating: nil, count: table.options.players))

        case (.answer(let offer, var replies), .reply(let reply)):
            guard let other = table.decider else { return false }
            switch reply {
            case .no: break
            case .yes: guard hands[other].contains(offer.take) else { return false }
            case .counter(let terms): guard terms.isSensible, terms != offer, hands[other].contains(terms.take) else { return false }
            }
            replies[other] = reply
            table.tell(.replied(other, reply))
            if table.seats.contains(where: { $0 != seat && replies[$0] == nil }) {
                table.phase = .answer(offer, replies)
            } else {
                // Se ninguém topou, a vez segue sem mais um clique.
                table.phase = replies.contains { $0 != nil && $0 != .no } ? .choose(offer, replies) : .main
            }

        case (.choose(let offer, let replies), .settle(let other)):
            guard table.seats.contains(other), RincaoRules.canSettle(self, with: other, replies) else { return false }
            var terms = offer
            if case .counter(let better) = replies[other] { terms = better }
            change(seat, by: terms.take - terms.give)
            change(other, by: terms.give - terms.take)
            table.tell(.traded(seat, with: other, terms))
            table.phase = .main

        case (.choose, .withdraw):
            table.phase = .main

        case (.main, .endTurn):
            startTurn((seat + 1) % table.options.players)

        default: return false
        }
        checkVictory()
        return true
    }

    /// Só quem está na vez pode vencer.
    private mutating func checkVictory() {
        guard !table.isFounding, table.points(turn) + cards[turn][.feast] >= table.options.target else { return }
        if case .over = table.phase { return }
        table.phase = .over(winner: turn)
        table.tell(.won(turn))
    }

    private mutating func spend(_ card: Card) -> Bool {
        guard !table.hasPlayedCard, cards[turn][card] > fresh[card] else { return false }
        cards[turn][card] -= 1
        table.cardCounts[turn] -= 1
        table.hasPlayedCard = true
        table.tell(.played(turn, card))
        return true
    }

    private mutating func startTurn(_ seat: Int) {
        table.turn = seat
        table.phase = .roll
        table.hasRolled = false
        table.hasPlayedCard = false
        table.offers = []
        table.turns += 1
        fresh = Cards()
    }

    /// Na ida e na volta: o último a fundar o primeiro rancho funda logo o segundo.
    private mutating func nextFounder() {
        let players = table.options.players
        let placed = table.ranchCount.reduce(0, +)
        if placed == 2 * players {
            startTurn(table.first)
            table.turns = 0
        } else {
            let step = placed < players ? placed : 2 * players - 1 - placed
            table.turn = (table.first + step) % players
            table.phase = .foundRanch
        }
    }

    private mutating func rollDice() {
        let (a, b) = roll()
        table.dice = [a, b]
        table.hasRolled = true
        table.tell(.rolled(turn, a, b))
        guard a + b == 7 else {
            table.phase = .main
            return produce(a + b)
        }
        let limit = table.options.handLimit
        let owed = table.handSizes.map { limit > 0 && $0 > limit ? $0 / 2 : 0 }
        table.phase = owed.contains { $0 > 0 } ? .discard(owed) : .haunt
    }
}

extension RincaoRules.Observation {
    /// O que um lugar deve ter na mão, arredondado, pelo que se viu nesta cadeira.
    public func expected(of seat: Int) -> Goods {
        var goods = Goods()
        for good in Good.allCases { goods[good] = Int((estimates[seat][good.rawValue] + 0.4).rounded(.down)) }
        return goods
    }

    /// Se a carta pode ser jogada agora.
    public func canPlay(_ card: Card) -> Bool {
        guard table.decider == seat, table.phase == .roll || table.phase == .main, !table.hasPlayedCard, cards[card] > fresh[card] else { return false }
        return switch card {
        case .feast: false
        case .roadwork: !table.roadSpots(seat).isEmpty
        case .sieve, .plenty, .broker: true
        }
    }

    /// As trocas com o armazém que juntas dão exatamente `draft`, ou `nil` se não há como.
    public func exchanges(for draft: Offer) -> [RincaoMove]? {
        guard draft.isSensible, hand.contains(draft.give), table.bank.contains(draft.take) else { return nil }
        var gives: [Good] = [], takes: [Good] = []
        for good in Good.allCases {
            let (count, rest) = draft.give[good].quotientAndRemainder(dividingBy: table.rate(seat, good))
            guard rest == 0 else { return nil }
            gives += Array(repeating: good, count: count)
            takes += Array(repeating: good, count: draft.take[good])
        }
        guard gives.count == takes.count else { return nil }
        return zip(gives, takes).map { .exchange(give: $0, take: $1) }
    }
}
