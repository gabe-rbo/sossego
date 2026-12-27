import CardCore
import SuiteCore

extension MauMauRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// Com mais de uma pessoa, a partida não acaba quando a primeira sai.
    public static func seating(_ people: Set<Int>, in state: State) -> State? {
        guard state.people != people.sorted() else { return nil }
        var next = state
        next.people = people.sorted()
        return next
    }

    /// As mãos dos outros e o monte são sorteados sempre do mesmo jeito entre as cartas que não estão à vista.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state.turned(to: seat.index)
        view.random = SeededGenerator(seed: 0)
        // No fim da rodada todos mostram o que sobrou.
        let isOpen = view.phase == .over
        let seen = Set((isOpen ? view.hands.flatMap { $0 } : view.hands[0]) + view.pile)
        var random = SeededGenerator(seed: 0)
        var hidden = random.shuffled(view.options.deck.filter { !seen.contains($0) })
        if !isOpen {
            for other in view.hands.indices.dropFirst() {
                let count = view.hands[other].count
                view.hands[other] = Array(hidden.suffix(count))
                hidden.removeLast(count)
            }
        }
        view.stock = hidden
        return view
    }

    public static func isIntermission(_ state: State) -> Bool { state.phase == .over && !state.isMatchOver }
}

extension MauMauRules.State {
    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        func seat(_ old: Int) -> Int { (old - viewer + seatCount) % seatCount }
        var next = self
        next.hands = hands.rotated(from: viewer)
        next.lacks = lacks.rotated(from: viewer)
        next.points = points.rotated(from: viewer)
        next.turn = seat(turn)
        next.starter = seat(starter)
        next.viewer = (self.viewer + viewer) % seatCount
        next.result = result.map { .init(winner: seat($0.winner), costs: $0.costs.rotated(from: viewer)) }
        next.people = people?.map(seat).sorted()
        next.events = events.map { event in
            switch event {
            case .played(let old, let card, let suit): .played(seat: seat(old), card: card, suit: suit)
            case .drew(let old, let count): .drew(seat: seat(old), count: count)
            case .passed(let old): .passed(seat: seat(old))
            case .skipped(let old): .skipped(seat: seat(old))
            case .reversed: .reversed
            case .forgot(let old, let count): .forgot(seat: seat(old), count: count)
            }
        }
        return next
    }
}
