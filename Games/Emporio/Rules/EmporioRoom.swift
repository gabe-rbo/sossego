import SuiteCore

extension EmporioRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// As encomendas secretas dos outros ficam sem carta, e os montes são trocados pelas cartas que ainda não se viram.
    ///
    /// A volta da mesa acaba em outro lugar da vista, então a jogada nunca é mostrada antes da resposta da mesa.
    public static func view(of state: EmporioState, for seat: Seat) -> EmporioState {
        let viewer = seat.index, count = state.options.players
        var table = state.seen(by: viewer)
        table.shops = table.shops.rotated(from: viewer)
        table.turn = (table.turn - viewer + count) % count
        let seen = Set(table.market.compactMap { $0 } + table.shops.flatMap { $0.cards + $0.orders.compactMap(\.card) })
        let decks = (0..<3).map { tier in
            Array(EmporioCard.all.filter { $0.tier == tier && !seen.contains($0.id) }.map(\.id).prefix(table.deckCounts[tier]))
        }
        let played = state.lastPlayed.map { played in
            played.map { EmporioState.Played(seat: ($0.seat - viewer + count) % count, move: $0.move, guest: $0.guest) }
        }
        return EmporioState(options: state.options, table: table, decks: decks, lastPlayed: played.rotated(from: viewer))
    }
}
