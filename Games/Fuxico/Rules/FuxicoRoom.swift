import SuiteCore

extension FuxicoRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// A mesa é toda à vista: só os próximos sorteios são segredo.
    public static func view(of state: FuxicoState, for seat: Seat) -> FuxicoState {
        var view = state
        let viewer = seat.index, count = state.options.players
        view.random = SeededGenerator(seed: 0)
        view.table = state.table.turned(to: viewer)
        view.lastTaken = state.lastTaken.map {
            .init(seat: ($0.seat - viewer + count) % count, move: $0.move, count: $0.count, tookThimble: $0.tookThimble)
        }
        view.lastSewing = state.lastSewing.rotated(from: viewer)
        return view
    }

    /// Só a jogada que fecha a rodada sorteia cestos.
    public static func isPredictable(_ move: Move, in view: FuxicoState) -> Bool {
        view.applying(move)?.table.round == view.table.round
    }
}
