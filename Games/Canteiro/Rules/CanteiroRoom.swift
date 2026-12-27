import SuiteCore

extension CanteiroRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.table.seatCount }

    public static func roomOptions(_ options: Options) -> Options {
        var options = options
        options.opponent = options.opponent.inRoom
        return options
    }

    /// Nada é escondido. Cada cor tem o próprio canto do jardim, então os lugares não giram: só muda quem olha.
    public static func view(of state: CanteiroState, for seat: Seat) -> CanteiroState {
        var view = state
        view.viewer = seat.index
        return view
    }

    public static func isPredictable(_ move: Move, in view: CanteiroState) -> Bool { true }
}
