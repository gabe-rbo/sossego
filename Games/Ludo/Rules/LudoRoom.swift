import SuiteCore

extension LudoRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.valid.players }

    public static func roomOptions(_ options: Options) -> Options {
        var options = options.valid
        options.isShared = false
        return options
    }

    public static func hostSeat(in state: State) -> Seat { Seat(state.viewer) }

    /// As cores são as mesmas para todos; só muda quem está olhando. Os próximos dados ficam no Mac que abriu a sala.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state.withoutLuck
        view.viewer = seat.index
        return view
    }

    public static func isPredictable(_ move: Move, in view: State) -> Bool { move != .roll }
}
