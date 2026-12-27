import SuiteCore

extension QuatroEmLinhaRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { 2 }

    public static func roomOptions(_ options: Options) -> Options {
        var options = options
        options.opponent = options.opponent.inRoom
        return options
    }

    public static func hostSeat(in state: State) -> Seat { state.humanColor.seat }

    /// Nada é escondido: só muda quem está olhando.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state
        if state.humanColor.seat != seat { view.humanColor = state.humanColor.opposite }
        return view
    }

    public static func isPredictable(_ move: Move, in view: State) -> Bool { true }
}
