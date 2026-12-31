import CardCore
import SuiteCore

extension CachetaRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// Com mais de uma pessoa, a partida não acaba quando a primeira sai.
    public static func seating(_ people: Set<Int>, in state: State) -> State? {
        guard state.people != people.sorted() else { return nil }
        var next = state
        next.people = people.sorted()
        return next
    }

    /// As mãos dos outros e o monte são sorteados sempre do mesmo jeito entre as cartas que ainda não se viram.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state.turned(to: seat.index)
        view.random = SeededGenerator(seed: 0)
        // Quem mais bateria com a mesma carta é segredo.
        view.claimants = Array(view.claimants.prefix(1))
        let winner = view.phase == .over && view.result?.win != nil ? view.result?.winner : nil
        var seen = Set(view.hands[0] + view.pile + view.pickups.flatMap { $0 } + [view.vira])
        // Quem bateu mostrou a mão.
        if let winner { seen.formUnion(view.hands[winner]) }
        var random = SeededGenerator(seed: 0)
        var hidden = random.shuffled(view.options.deck.filter { !seen.contains($0) })
        for other in view.hands.indices.dropFirst() where other != winner {
            let known = view.pickups[other], count = view.hands[other].count - known.count
            view.hands[other] = known + hidden.suffix(count)
            hidden.removeLast(count)
        }
        view.stock = hidden
        return view
    }

    public static func isIntermission(_ state: State) -> Bool { state.phase == .over && !state.isMatchOver }
}

extension CachetaRules.State {
    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        func seat(_ old: Int) -> Int { (old - viewer + seatCount) % seatCount }
        var next = self
        next.hands = hands.rotated(from: viewer)
        next.pickups = pickups.rotated(from: viewer)
        next.lives = lives.rotated(from: viewer)
        next.turn = seat(turn)
        next.starter = seat(starter)
        next.claimants = claimants.map(seat)
        next.deciders = deciders.map(seat)
        next.ran = ran.rotated(from: viewer)
        next.result = result.map { .init(winner: $0.winner.map(seat), win: $0.win, cost: $0.cost) }
        next.people = people?.map(seat).sorted()
        return next
    }
}
