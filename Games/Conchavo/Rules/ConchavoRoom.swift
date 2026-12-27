import SuiteCore

extension ConchavoRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// Os aliados dos outros, o monte e o que a cartomante mostra a outro vão virados para baixo. No fim, quem venceu
    /// mostra os seus.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state.turned(to: seat.index)
        view.random = SeededGenerator(seed: 0)
        view.deck = Array(repeating: Hand.unknown, count: view.deck.count)
        guard view.phase != .over else { return view }
        for other in view.hands.indices.dropFirst() {
            view.hands[other] = Hand(Array(repeating: Hand.unknown, count: view.hands[other].count))
        }
        if view.turn != 0, view.drawn >= 0 { view.drawn = Hand.unknown }
        return view
    }

    public static func tableMove(_ move: Move, from seat: Seat, in state: State) -> Move { move.shifted(by: seat.index, state.hands.count) }

    /// Qual das duas cartas saiu da mão, contando da esquerda, só interessa a quem as segura.
    public static func shownMove(_ move: Move, by author: Seat, to viewer: Seat, in state: State) -> Move {
        if author != viewer {
            if case .lose = move { return .lose(0) }
            if case .keep(.some) = move { return .keep(0) }
        }
        return move.shifted(by: -viewer.index, state.hands.count)
    }
}

extension ConchavoRules.Move {
    fileprivate func shifted(by offset: Int, _ players: Int) -> Self {
        guard case .act(let action, let target?) = self else { return self }
        return .act(action, on: (target + offset + players) % players)
    }
}

extension ConchavoRules.State {
    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        let count = hands.count
        func seat(_ old: Int) -> Int { (old - viewer + count) % count }
        var next = self
        next.hands = hands.rotated(from: viewer)
        for role in 0..<fallen.count / count {
            for old in 0..<count { next.fallen[role * count + seat(old)] = fallen[role * count + old] }
        }
        next.coins = coins.rotated(from: viewer)
        next.turn = seat(turn)
        if case .lose(let loser, let step) = phase { next.phase = .lose(seat(loser), then: step) }
        next.target = target.map(seat)
        next.blocker = blocker.map(seat)
        next.waiting = 0
        for old in 0..<count where waiting & (1 << UInt8(old)) != 0 { next.waiting |= 1 << UInt8(seat(old)) }
        next.responder = seat(responder)
        next.claimed = claimed.rotated(from: viewer)
        next.chances = chances.rotated(from: viewer)
        next.doubts = doubts.rotated(from: viewer)
        next.caught = caught.rotated(from: viewer)
        next.log = log.map { event in
            switch event {
            case .acted(let who, let action, let target): .acted(seat(who), action, target: target.map(seat))
            case .blocked(let who, let role): .blocked(seat(who), role)
            case .challenged(let by, let who, let role, let had): .challenged(by: seat(by), seat(who), role, had: had)
            case .lost(let who, let role): .lost(seat(who), role)
            case .succeeded(let who, let action, let target, let coins):
                .succeeded(seat(who), action, target: target.map(seat), coins: coins)
            case .stopped(let who, let action, let by, let coins): .stopped(seat(who), action, by: seat(by), coins: coins)
            case .readFortune(let who, let swapped): .readFortune(seat(who), swapped: swapped)
            }
        }
        return next
    }
}
