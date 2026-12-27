import SuiteCore

extension CorreioRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// Só vão as cartas que quem olha viu. No lugar das outras vão cartas que ainda não saíram, sempre na mesma ordem.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state.turned(to: seat.index)
        let players = view.players, isPlaying = view.phase == .play
        view.random = SeededGenerator(seed: 0)
        // Que alguém conhece a minha carta eu sei, porque foi à vista de todos.
        for eye in 1..<players {
            for owner in 1..<players { view.known[eye * players + owner] = 0 }
        }
        var left = Guest.allCases.map { Int8($0.copies) }
        func take(_ card: Int8) { if card > 0 { left[Int(card) - 1] -= 1 } }
        for guest in Guest.allCases { left[guest.rawValue - 1] -= view.seen[guest.rawValue] }
        // No fim da rodada todos mostram as cartas.
        for owner in view.hands.indices where view.hands[owner] != 0 {
            take(isPlaying && owner != 0 ? view.known[owner] : view.hands[owner])
        }
        if !isPlaying { take(view.aside) }
        if view.turn == 0 { take(view.drawn) }
        var random = SeededGenerator(seed: 0)
        var hidden = random.shuffled(left.enumerated().flatMap { Array(repeating: Int8($0.offset + 1), count: Int($0.element)) })
        if isPlaying {
            for owner in 1..<players where view.hands[owner] != 0 {
                view.hands[owner] = view.known[owner] != 0 ? view.known[owner] : hidden.removeLast()
            }
            if view.aside != 0 { view.aside = hidden.removeLast() }
            if view.turn != 0 { view.drawn = hidden.removeLast() }
        }
        view.deck = hidden
        return view
    }

    public static func tableMove(_ move: Move, from seat: Seat, in state: State) -> Move { move.shifted(by: seat.index, state.players) }
    public static func shownMove(_ move: Move, by author: Seat, to viewer: Seat, in state: State) -> Move {
        move.shifted(by: -viewer.index, state.players)
    }

    public static func isIntermission(_ state: State) -> Bool { state.phase == .roundOver }
}

extension CorreioRules.Move {
    fileprivate func shifted(by offset: Int, _ players: Int) -> Self {
        guard case .play(let guest, let target?, let guess) = self else { return self }
        return .play(guest, on: (target + offset + players) % players, guess: guess)
    }
}

extension CorreioRules.State {
    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        func seat(_ old: Int) -> Int { (old - viewer + players) % players }
        var next = self
        next.hands = hands.rotated(from: viewer)
        next.turn = seat(turn)
        next.protected = protected.rotated(from: viewer)
        next.discards = discards.rotated(from: viewer)
        next.totals = totals.rotated(from: viewer)
        for eye in 0..<players {
            for owner in 0..<players { next.known[seat(eye) * players + seat(owner)] = known[eye * players + owner] }
        }
        next.excluded = excluded.rotated(from: viewer)
        next.tell = tell.rotated(from: viewer)
        next.wins = wins.rotated(from: viewer)
        // O primeiro da lista abre a próxima rodada: a ordem fica a da mesa.
        next.roundWinners = roundWinners.map(seat)
        next.log = log.map { event in
            switch event {
            case .played(let who, let guest, let target, let guess):
                .played(seat(who), guest, target: target.map(seat), guess: guess)
            case .guessed: event
            case .compared(let loser): .compared(loser: loser.map(seat))
            case .discarded(let who, let guest): .discarded(seat(who), guest)
            case .out(let who, let guest): .out(seat(who), guest)
            }
        }
        return next
    }
}
