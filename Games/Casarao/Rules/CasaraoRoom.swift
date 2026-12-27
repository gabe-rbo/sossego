import SuiteCore

extension CasaraoRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// Só vai o que o lugar viu. As outras cartas vão marcadas como escondidas, sem nenhum palpite no lugar.
    public static func view(of state: State, for seat: Seat) -> State { state.redacted(for: seat.index).turned(to: seat.index) }

    /// Nenhuma jogada cita um lugar da mesa. A carta mostrada só aparece para quem perguntou.
    public static func shownMove(_ move: Move, by author: Seat, to viewer: Seat, in state: State) -> Move {
        guard case .show = move, viewer != author, state.phase != .over, state.inquiries.last?.asker != viewer.index else { return move }
        return .end
    }

    /// Andar não depende de nada escondido.
    public static func isPredictable(_ move: Move, in view: State) -> Bool { !reveals(move, from: view, to: view) }
}

extension CasaraoRules.State {
    /// A mesma mesa, contada a partir de outro lugar. Os personagens continuam os mesmos.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        func seat(_ old: Int) -> Int { (old - viewer + players) % players }
        var next = self
        next.holder = holder.map { $0 < 0 ? $0 : Int8(seat(Int($0))) }
        next.handCounts = handCounts.rotated(from: viewer)
        next.pawns = pawns.rotated(from: viewer)
        next.isOut = isOut.rotated(from: viewer)
        next.turn = seat(turn)
        if case .answer(let old) = phase { next.phase = .answer(seat(old)) }
        next.winner = winner.map(seat)
        for index in inquiries.indices {
            next.inquiries[index].asker = seat(inquiries[index].asker)
            next.inquiries[index].answerer = inquiries[index].answerer.map(seat)
        }
        for index in accusations.indices { next.accusations[index].seat = seat(accusations[index].seat) }
        next.log = log.map { event in
            switch event {
            case .walked(let who, let place, let byPassage): .walked(seat(who), to: place, byPassage: byPassage)
            case .stayed(let who): .stayed(seat(who))
            case .asked, .showed: event
            case .accused(let who, let theory, let isRight): .accused(seat(who), theory, isRight: isRight)
            }
        }
        return next
    }
}
