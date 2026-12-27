import SuiteCore

extension ContendaRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// A partida só acaba antes da hora se todas as pessoas forem eliminadas.
    public static func seating(_ people: Set<Int>, in state: State) -> State? {
        let isPerson = state.table.seats.map(people.contains)
        guard isPerson != state.table.isPerson else { return nil }
        var next = state
        next.table.isPerson = isPerson
        return next
    }

    /// A mesa, a própria mão e o próprio objetivo. As mãos dos outros e o monte trazem, em ordem, as cartas que faltam.
    public static func view(of state: State, for seat: Seat) -> State {
        let me = seat.index, players = state.table.options.players
        var view = state
        view.table = state.table.turned(to: me)
        view.dice = SeededGenerator(seed: 0)
        view.goals = state.goals.rotated(from: me).map { $0.turned(to: me, players) }
        view.hands = state.hands.rotated(from: me)
        // No fim, os objetivos e as cartas de todos aparecem.
        if state.table.isOver {
            view.deck = state.deck.sorted()
            return view
        }
        for other in 1..<players { view.goals[other] = .hidden }
        var unseen = (view.hands[1...].joined() + state.deck).sorted()
        for other in 1..<players {
            view.hands[other] = Array(unseen.prefix(view.table.cardCounts[other]))
            unseen.removeFirst(view.hands[other].count)
        }
        view.deck = unseen
        return view
    }

    public static func isPredictable(_ move: Move, in view: State) -> Bool {
        switch move {
        case .exchange, .place, .occupy, .redeploy: applying(move, to: view).map { !$0.table.isOver } ?? false
        case .attack, .assault, .endTurn: false
        }
    }
}

extension Goal {
    fileprivate func turned(to viewer: Int, _ players: Int) -> Self {
        if case .eliminate(let target) = self { .eliminate((target - viewer + players) % players) } else { self }
    }
}

extension ContendaTable {
    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        let count = options.players
        func seat(_ old: Int) -> Int { old < 0 ? old : (old - viewer + count) % count }
        func turned(_ battle: Battle) -> Battle {
            var next = battle
            (next.attacker, next.defender) = (seat(battle.attacker), seat(battle.defender))
            return next
        }
        var next = self
        next.owner = owner.map { Int8(seat(Int($0))) }
        next.isAlive = isAlive.rotated(from: viewer)
        next.isPerson = isPerson.rotated(from: viewer)
        next.cardCounts = cardCounts.rotated(from: viewer)
        next.turn = seat(turn)
        next.first = seat(first)
        next.battle = battle.map(turned)
        if case .over(let winner, let ending) = phase { next.phase = .over(winner: seat(winner), ending) }
        next.news = news.map { event in
            switch event {
            case .began(let who, let troops): .began(seat(who), troops: troops)
            case .placed(let who, let place, let count): .placed(seat(who), at: place, count: count)
            case .exchanged(let who, let troops): .exchanged(seat(who), troops: troops)
            case .fought(let battle): .fought(turned(battle))
            case .eliminated(let who, let by): .eliminated(seat(who), by: seat(by))
            case .moved(let who, let from, let to, let count): .moved(seat(who), from: from, to: to, count: count)
            case .drew(let who): .drew(seat(who))
            case .won(let who): .won(seat(who))
            }
        }
        return next
    }
}
