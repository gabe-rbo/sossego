import SuiteCore

extension VeredasRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }

    public static func roomOptions(_ options: Options) -> Options {
        var options = options
        options.opponent = options.opponent.inRoom
        return options
    }

    /// Só a ordem das peças que faltam é segredo. Os lugares não giram, para cada bandeirinha ter a mesma cor em todos
    /// os Macs: só muda quem olha.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state
        view.bag.sort()
        view.viewer = seat.index
        return view
    }
}
