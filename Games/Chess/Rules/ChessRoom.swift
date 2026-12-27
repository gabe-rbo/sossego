import SuiteCore

extension ChessRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { 2 }

    public static func roomOptions(_ options: Options) -> Options {
        Options(opponent: options.opponent.inRoom, humanColor: options.humanColor)
    }

    public static func hostSeat(in state: ChessState) -> Seat { state.humanColor.seat }

    public static func view(of state: ChessState, for seat: Seat) -> ChessState {
        state.seen(by: seat == ChessColor.white.seat ? .white : .black)
    }

    public static func isPredictable(_ move: ChessMove, in view: ChessState) -> Bool { true }
}
