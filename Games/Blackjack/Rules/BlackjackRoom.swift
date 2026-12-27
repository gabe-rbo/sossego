import CardCore
import SuiteCore

extension BlackjackRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options {
        var options = options
        options.players = max(2, options.players)
        return options
    }

    /// Com mais de uma pessoa, a partida não acaba quando a primeira fica sem fichas.
    public static func seating(_ people: Set<Int>, in state: State) -> State? {
        guard state.people != people.sorted() else { return nil }
        var next = state
        next.people = people.sorted()
        return next
    }

    /// Só a carta fechada da banca e a ordem do sapato são segredo: as duas saem do mesmo sorteio, sempre igual.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state.turned(to: seat.index)
        view.random = SeededGenerator(seed: 0)
        view.deal(hidden: Set(view.shoe + (view.isHoleHidden ? [view.dealer[1]] : [])), random: SeededGenerator(seed: 0))
        return view
    }

    public static func isIntermission(_ state: State) -> Bool { state.phase == .over && !state.isMatchOver }
}

extension BlackjackRules.State {
    /// Espalha as cartas escondidas pela carta fechada e pelo sapato. Se a banca já disse que não tem blackjack, a
    /// fechada não pode completar um.
    mutating func deal(hidden: Set<Card>, random: SeededGenerator) {
        var random = random
        shoe = random.shuffled(hidden.sorted { $0.id < $1.id })
        guard isHoleHidden else { return }
        let hole = shoe.lastIndex { !hasPeeked || ![dealer[0], $0].isNatural }!
        dealer[1] = shoe.remove(at: hole)
    }

    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        func seat(_ old: Int) -> Int { (old - viewer + seatCount) % seatCount }
        var next = self
        next.players = players.rotated(from: viewer)
        next.turn = seat(turn)
        next.first = seat(first)
        next.people = people?.map(seat).sorted()
        next.viewer = (self.viewer + viewer) % seatCount
        return next
    }
}
