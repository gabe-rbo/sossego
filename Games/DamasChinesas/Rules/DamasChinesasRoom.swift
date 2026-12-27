import SuiteCore

extension DamasChinesasRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.valid.players }

    public static func roomOptions(_ options: Options) -> Options {
        var options = options.valid
        options.opponent = options.opponent.inRoom
        return options
    }

    public static func hostSeat(in state: State) -> Seat { Seat(state.viewer) }

    /// Nada é escondido: só muda quem está olhando.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state
        view.viewer = seat.index
        return view
    }

    public static func isPredictable(_ move: Move, in view: State) -> Bool { true }
}
