import CardCore
import SuiteCore

extension CopasRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { seatCount }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// As mãos dos outros são sorteadas sempre do mesmo jeito entre as cartas que ainda não se viram.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state.turned(to: seat.index)
        view.random = SeededGenerator(seed: 0)
        let giver = (4 - view.passOffset) % 4
        for other in 1..<4 where view.passed[other] != nil {
            // Só se sabe quais cartas se recebeu, e só depois da troca.
            if other != giver || view.phase == .pass { view.passed[other] = [] }
        }
        let seen = Set(view.hands[0] + view.tricks.flatMap { $0.plays.map(\.card) })
        var random = SeededGenerator(seed: 0)
        var hidden = random.shuffled([Card].decks().filter { !seen.contains($0) })
        for other in 1..<4 {
            let count = view.hands[other].count
            view.hands[other] = Array(hidden.suffix(count))
            hidden.removeLast(count)
        }
        return view
    }

    /// O que os outros passaram é segredo.
    public static func shownMove(_ move: Move, by author: Seat, to viewer: Seat, in state: State) -> Move {
        if case .pass = move, author != viewer { .pass([]) } else { move }
    }

    public static func isIntermission(_ state: State) -> Bool { state.phase == .over && !state.isMatchOver }
}

extension CopasRules.State {
    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        func seat(_ old: Int) -> Int { (old - viewer + 4) % 4 }
        var next = self
        next.hands = hands.rotated(from: viewer)
        next.passed = passed.rotated(from: viewer)
        next.tricks = tricks.map { trick in
            .init(leader: seat(trick.leader), plays: trick.plays.map { .init(seat: seat($0.seat), card: $0.card) })
        }
        next.turn = seat(turn)
        next.scores = scores.rotated(from: viewer)
        next.results = results.map { .init(points: $0.points.rotated(from: viewer), moonSeat: $0.moonSeat.map(seat)) }
        next.firstToPass = seat(firstToPass ?? 0)
        return next
    }
}
