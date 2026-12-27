import SuiteCore

extension GomokuRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { 2 }

    public static func roomOptions(_ options: Options) -> Options {
        var options = options
        options.opponent = options.opponent.inRoom
        return options
    }

    public static func hostSeat(in state: State) -> Seat { state.humanSeat }

    /// Nada é escondido: só muda quem está olhando.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state
        if state.humanSeat != seat { view.humanSeat = seat }
        return view
    }

    public static func isPredictable(_ move: Move, in view: State) -> Bool { true }
}
