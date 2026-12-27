import SuiteCore

extension BatalhaNavalRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { 2 }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// Do outro mar vai só o que os tiros mostraram. Os navios aparecem inteiros no fim, como contra o computador.
    public static func view(of state: BatalhaNavalState, for seat: Seat) -> BatalhaNavalState {
        var view = state
        if seat != person {
            view.seas.reverse()
            view.turn = Seat(1 - state.turn.index)
        }
        view.random = SeededGenerator(seed: 0)
        guard view.winner == nil, view.seas[1].veil == nil else { return view }
        view.seas[1].veil = .init(marks: view.marks(on: 1), lengths: view.knownAfloat(on: 1))
        view.seas[1].ships = view.options.announcesSunk ? view.seas[1].ships.filter(view.seas[1].isSunk) : []
        return view
    }

    public static func tableMove(_ move: Move, from seat: Seat, in state: BatalhaNavalState) -> Move {
        seat == person ? move : mirrored(move)
    }

    /// Onde o outro pôs um navio é segredo: só se sabe que ele mexeu na frota.
    public static func shownMove(_ move: Move, by author: Seat, to viewer: Seat, in state: BatalhaNavalState) -> Move {
        let move = viewer == person ? move : mirrored(move)
        if case .placeOther = move { return .shuffleOther }
        return move
    }

    private static func mirrored(_ move: Move) -> Move {
        switch move {
        case .place(let index, let ship): .placeOther(index, ship)
        case .placeOther(let index, let ship): .place(index, ship)
        case .shuffle: .shuffleOther
        case .shuffleOther: .shuffle
        case .start, .fire: move
        }
    }

    /// Os dois arrumam a frota ao mesmo tempo, e a batalha começa quando os dois estão prontos.
    public static func isIntermission(_ state: BatalhaNavalState) -> Bool { state.isPlacing }

    public static func needsEveryone(_ move: Move, in state: BatalhaNavalState) -> Bool { move == .start }
    public static func isIndependent(_ move: Move, in state: BatalhaNavalState) -> Bool { true }

    public static func isPredictable(_ move: Move, in view: BatalhaNavalState) -> Bool {
        if case .place = move { true } else { false }
    }
}
