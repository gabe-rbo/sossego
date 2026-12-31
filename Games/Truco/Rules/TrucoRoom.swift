import SuiteCore

extension TrucoRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.seatCount }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// Em dupla, quem responde é uma pessoa, se houver alguma daquele lado.
    public static func seating(_ people: Set<Int>, in state: State) -> State? {
        guard state.people != people.sorted() else { return nil }
        var next = state
        next.people = people.sorted()
        return next
    }

    /// Mãos alheias, cartas cobertas e o resto do baralho são sorteados sempre do mesmo jeito, a partir do que se vê.
    public static func view(of state: State, for seat: Seat) -> State {
        let turned = state.turned(to: seat.index)
        var random = SeededGenerator(seed: 0)
        var view = State(imagining: observation(of: turned, for: Seat(0)), random: &random)
        view.result = turned.result
        return view
    }

    public static func isIntermission(_ state: State) -> Bool { state.phase == .over && !state.isMatchOver }
}

extension TrucoRules.State {
    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        let count = options.seatCount
        func seat(_ old: Int) -> Int { (old - viewer + count) % count }
        func team(_ old: Int) -> Int { (old + viewer) % 2 }
        var next = self
        next.hands = hands.rotated(from: viewer)
        next.tricks = tricks.map { trick in
            .init(leader: seat(trick.leader),
                  plays: trick.plays.map { .init(seat: seat($0.seat), card: $0.card, isCovered: $0.isCovered) })
        }
        next.turn = seat(turn)
        next.starter = seat(starter)
        next.lastRaiser = lastRaiser.map(team)
        next.calls = calls.map { .init(seat: seat($0.seat), kind: $0.kind, step: $0.step, trick: $0.trick) }
        next.scores = scores.rotated(from: viewer % 2)
        next.games = games.rotated(from: viewer % 2)
        next.habits = habits.rotated(from: viewer % 2)
        next.specialTeams = specialTeams.map(team).sorted()
        next.result = result.map { .init(team: $0.team.map(team), points: $0.points, byRunning: $0.byRunning) }
        next.people = people?.map(seat).sorted()
        return next
    }
}
