import SuiteCore

extension TropeadaRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// Mãos, encomendas e escolhas dos outros ficam de fora, e os montes são trocados por cartas que ainda não se viram.
    public static func view(of state: TropeadaState, for seat: Seat) -> TropeadaState {
        let viewer = seat.index, count = state.options.players
        func turned(_ old: Int) -> Int { (old - viewer + count) % count }
        var view = state
        view.table = state.seen(by: viewer)
        view.table.players = view.table.players.rotated(from: viewer)
        view.table.owners = view.table.owners.map { $0.map(turned) }
        view.table.turn = turned(view.table.turn)
        view.lastPlayed = state.lastPlayed.rotated(from: viewer)
        view.random = SeededGenerator(seed: 0)
        view.firstOffers = state.firstOffers.map { _ in [] }

        var unseen = TropeadaTable.deck - view.table.discard
        for case let card? in view.table.market { unseen[card] -= 1 }
        for player in view.table.players { unseen = unseen - (player.hand ?? player.shown) }
        var random = SeededGenerator(seed: 0)
        let cards = random.shuffled((0...Load.lead).flatMap { Array(repeating: $0, count: unseen[$0]) })
        view.deck = Array(cards.prefix(view.table.deckCount))

        var known = Set(view.table.players.flatMap { $0.orders ?? [] })
        if !view.isOver, case let .choosing(offer?, _, _) = view.table.phase { known.formUnion(offer) }
        let orders = TropeadaMap.orders.indices.filter { !TropeadaMap.orders[$0].isLong && !known.contains($0) }
        view.orderDeck = Array(random.shuffled(orders).prefix(view.table.orderDeckCount))
        return view
    }

    /// Com quais encomendas alguém ficou é segredo.
    public static func shownMove(_ move: Move, by author: Seat, to viewer: Seat, in state: TropeadaState) -> Move {
        if case .keep = move, author != viewer { return .keep([]) }
        return move
    }

    /// Abrir uma trilha não mostra nada novo, a não ser que faltem cartas abertas para repor.
    public static func isPredictable(_ move: Move, in view: TropeadaState) -> Bool {
        guard case .open = move, let next = view.applying(move) else { return false }
        return !next.isOver && next.table.market == view.table.market && next.table.deckCount == view.table.deckCount
    }
}
