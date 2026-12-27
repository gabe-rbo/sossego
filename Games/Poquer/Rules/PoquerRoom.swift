import CardCore
import SuiteCore

extension PoquerRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// Com mais de uma pessoa, a partida não acaba quando a primeira fica sem fichas.
    public static func seating(_ people: Set<Int>, in state: State) -> State? {
        guard state.people != people.sorted() else { return nil }
        var next = state
        next.people = people.sorted()
        return next
    }

    /// As mãos que ninguém mostrou e o baralho são segredo, também de quem desistiu e também no fim: no lugar deles vão
    /// cartas tiradas do mesmo sorteio, sempre igual.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state.turned(to: seat.index)
        view.random = SeededGenerator(seed: 0)
        view.redeal(knowing: 0, random: SeededGenerator(seed: 0))
        return view
    }

    public static func isIntermission(_ state: State) -> Bool { state.isOver && !state.isMatchOver }
}

extension PoquerRules.State {
    /// Troca entre si as cartas que o lugar `viewer` não conhece.
    mutating func redeal(knowing viewer: Int, random: SeededGenerator) {
        var random = random
        let hidden = players.indices.filter { $0 != viewer && !players[$0].isShown && !players[$0].cards.isEmpty }
        deck = random.shuffled((deck + hidden.flatMap { players[$0].cards }).sorted { $0.id < $1.id })
        for seat in hidden { players[seat].cards = [deck.removeLast(), deck.removeLast()] }
    }

    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        func seat(_ old: Int) -> Int { (old - viewer + seatCount) % seatCount }
        var next = self
        next.players = players.rotated(from: viewer)
        next.turn = seat(turn)
        next.button = seat(button)
        for index in events.indices { next.events[index].seat = seat(events[index].seat) }
        for index in awards.indices { next.awards[index].winners = awards[index].winners.map(seat).sorted() }
        next.people = people?.map(seat).sorted()
        next.viewer = (self.viewer + viewer) % seatCount
        return next
    }
}
