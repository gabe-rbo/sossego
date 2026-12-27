import SuiteCore

extension GoRules: RoomRules {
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

    /// Quais grupos estão mortos se combina: qualquer um marca ou volta a jogar, mas o resultado só vale quando os dois
    /// aceitam.
    public static func isIntermission(_ state: State) -> Bool { state.phase == .counting }
    public static func needsEveryone(_ move: Move, in state: State) -> Bool { move == .accept }

    public static func isPredictable(_ move: Move, in view: State) -> Bool { true }
}
