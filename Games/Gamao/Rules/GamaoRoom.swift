import SuiteCore

extension GamaoRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { 2 }

    public static func roomOptions(_ options: Options) -> Options {
        var options = options
        options.opponent = options.opponent.inRoom
        return options
    }

    /// Cada pessoa se vê com as claras, na casa de baixo. Só os próximos dados são segredo.
    public static func view(of state: GamaoState, for seat: Seat) -> GamaoState {
        var view = seat == Seat(0) ? state : state.swapped
        view.random = SeededGenerator(seed: 0)
        return view
    }

    public static func isIntermission(_ state: GamaoState) -> Bool { state.phase == .between && state.winner == nil }

    public static func isPredictable(_ move: Move, in view: GamaoState) -> Bool {
        switch move {
        case .roll, .nextGame: false
        case .step, .endTurn, .double, .accept, .decline: true
        }
    }
}

extension GamaoState {
    /// A mesma partida com as cores trocadas. Os passos já são contados do ponto de vista de quem anda.
    fileprivate var swapped: GamaoState {
        var next = self
        next.board = GamaoBoard(board.duel(for: .dark), for: .light)
        next.turn = turn.opposite
        next.trace = trace.map { Trace(player: $0.player.opposite, step: $0.step, isHit: $0.isHit) }
        next.cubeOwner = cubeOwner?.opposite
        next.score = score.reversed()
        next.lastEnd = lastEnd.map { GameEnd(winner: $0.winner.opposite, kind: $0.kind, points: $0.points) }
        return next
    }
}
