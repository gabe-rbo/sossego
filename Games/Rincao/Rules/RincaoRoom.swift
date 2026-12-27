import SuiteCore

extension RincaoRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// A mesa, a própria mão e o que dá para deduzir das outras. Os bens dos outros são repartidos de um jeito que só
    /// depende do que está à vista: o que falta no armazém e o que cada um mostrou ter ao responder a uma proposta.
    public static func view(of state: State, for seat: Seat) -> State {
        let me = seat.index, count = state.table.options.players
        func turned(_ old: Int) -> Int { (old - me + count) % count }
        var view = state
        view.table = state.table.turned(to: me)
        view.dice = SeededGenerator(seed: 0)
        view.theft = SeededGenerator(seed: 0)
        view.bag = []
        view.deck = Array(repeating: .sieve, count: state.table.deckCount)
        if state.turn != me { view.fresh = Cards() }
        view.lastTheft = state.lastTheft.flatMap {
            $0.by == me || $0.from == me ? .init(by: turned($0.by), from: turned($0.from), good: $0.good) : nil
        }
        view.estimates = Array(repeating: [], count: count)
        view.estimates[0] = state.estimates[me].rotated(from: me)
        // No fim, as festas de todos aparecem.
        view.cards = state.cards.rotated(from: me)
        if !status(of: state).isFinished { for other in 1..<count { view.cards[other] = Cards() } }

        view.hands = Array(repeating: Goods(), count: count)
        view.hands[0] = state.hands[me]
        if case .choose(let offer, let replies) = view.table.phase {
            for other in 1..<count {
                switch replies[other] {
                case .yes: view.hands[other] = offer.take
                case .counter(let terms): view.hands[other] = terms.take
                case .no, nil: break
                }
            }
        }
        var pool = Goods.each(Supply.bank) - view.table.bank
        for hand in view.hands { pool -= hand }
        for other in 1..<count {
            for good in Good.allCases {
                let taken = min(pool[good], view.table.handSizes[other] - view.hands[other].total)
                view.hands[other][good] += taken
                pool[good] -= taken
            }
        }
        return view
    }

    public static func tableMove(_ move: Move, from seat: Seat, in state: State) -> Move {
        move.shifted(by: seat.index, state.table.options.players)
    }

    /// Tudo o que se faz é à vista de todos, até os bens que se entregam ao redemoinho.
    public static func shownMove(_ move: Move, by author: Seat, to viewer: Seat, in state: State) -> Move {
        move.shifted(by: -viewer.index, state.table.options.players)
    }

    public static func isPredictable(_ move: Move, in view: State) -> Bool {
        switch move {
        case .found, .pave, .upgrade, .exchange, .endTurn: break
        case .withdraw: guard case .freeRoads = view.table.phase else { return false }
        default: return false
        }
        // Quem vence mostra as festas de todos.
        return applying(move, to: view).map { !status(of: $0).isFinished } ?? false
    }
}

extension RincaoMove {
    fileprivate func shifted(by offset: Int, _ players: Int) -> Self {
        switch self {
        case .haunt(let tile, let victim?): .haunt(tile: tile, victim: (victim + offset + players) % players)
        case .settle(let other): .settle(with: (other + offset + players) % players)
        default: self
        }
    }
}

extension RincaoTable {
    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        let count = options.players
        func seat(_ old: Int) -> Int { (old - viewer + count) % count }
        var next = self
        next.buildings = buildings.map { $0 < 0 ? $0 : Int8(2 * seat(Int($0) / 2)) + $0 % 2 }
        next.roads = roads.map { $0 < 0 ? $0 : Int8(seat(Int($0))) }
        next.handSizes = handSizes.rotated(from: viewer)
        next.cardCounts = cardCounts.rotated(from: viewer)
        next.sieves = sieves.rotated(from: viewer)
        next.roadLengths = roadLengths.rotated(from: viewer)
        next.longRoadHolder = longRoadHolder.map(seat)
        next.sieveHolder = sieveHolder.map(seat)
        next.ranchCount = ranchCount.rotated(from: viewer)
        next.townCount = townCount.rotated(from: viewer)
        next.roadCount = roadCount.rotated(from: viewer)
        next.income = income.rotated(from: viewer)
        next.rates = rates.rotated(from: viewer)
        next.first = seat(first)
        next.turn = seat(turn)
        switch phase {
        case .discard(let owed): next.phase = .discard(owed.rotated(from: viewer))
        case .answer(let offer, let replies): next.phase = .answer(offer, replies.rotated(from: viewer))
        case .choose(let offer, let replies): next.phase = .choose(offer, replies.rotated(from: viewer))
        case .over(let winner): next.phase = .over(winner: seat(winner))
        case .foundRanch, .foundRoad, .roll, .haunt, .main, .freeRoads: break
        }
        next.news = news.map { event in
            switch event {
            case .rolled(let who, let a, let b): .rolled(seat(who), a, b)
            case .gained(let who, let goods): .gained(seat(who), goods)
            case .shortage: event
            case .built(let who, let what): .built(seat(who), what)
            case .boughtCard(let who): .boughtCard(seat(who))
            case .played(let who, let card): .played(seat(who), card)
            case .tookAll(let who, let good, let total): .tookAll(seat(who), good, total)
            case .tookFromStore(let who, let goods): .tookFromStore(seat(who), goods)
            case .lost(let who, let goods): .lost(seat(who), goods)
            case .moved(let who, let tile): .moved(seat(who), tile: tile)
            case .stole(let who, let from): .stole(seat(who), from: seat(from))
            case .exchanged(let who, let offer): .exchanged(seat(who), offer)
            case .offered(let who, let offer): .offered(seat(who), offer)
            case .replied(let who, let reply): .replied(seat(who), reply)
            case .traded(let who, let other, let offer): .traded(seat(who), with: seat(other), offer)
            case .longRoad(let who): .longRoad(who.map(seat))
            case .manySieves(let who): .manySieves(seat(who))
            case .won(let who): .won(seat(who))
            }
        }
        return next
    }
}
