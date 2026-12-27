import SuiteCore

extension BuracoRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.seatCount }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// Mãos alheias, mortos e monte são sorteados sempre do mesmo jeito, a partir do que se vê.
    public static func view(of state: State, for seat: Seat) -> State {
        let turned = state.turned(to: seat.index)
        var random = SeededGenerator(seed: 0)
        var view = State(imagining: observation(of: turned, for: Seat(0)), random: &random)
        view.results = turned.results
        view.turns = turned.turns
        return view
    }

    public static func isIntermission(_ state: State) -> Bool { state.phase == .over && !state.isMatchOver }
}

extension BuracoRules.State {
    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        let count = options.seatCount, side = viewer % 2
        func seat(_ old: Int) -> Int { (old - viewer + count) % count }
        var next = self
        next.hands = hands.rotated(from: viewer)
        next.known = known.rotated(from: viewer)
        next.turns = turns.rotated(from: viewer)
        next.turn = seat(turn)
        next.starter = seat(starter)
        next.scores = scores.rotated(from: side)
        next.melds = melds.rotated(from: side)
        next.tookMorto = tookMorto.rotated(from: side)
        next.results = results.map { .init(teams: $0.teams.rotated(from: side), wentOut: $0.wentOut.map(seat)) }
        return next
    }
}
