import SuiteCore

extension DominoRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.seatCount }
    public static func roomOptions(_ options: Options) -> Options { options }

    /// As mãos dos outros e o monte são sorteados sempre do mesmo jeito entre as peças que ainda não se viram. No fim da
    /// rodada as mãos estão abertas.
    public static func view(of state: DominoState, for seat: Seat) -> DominoState {
        var view = state.turned(to: seat.index)
        view.random = SeededGenerator(seed: 0)
        // Dizer qual é a peça da saída, antes de ela sair, mostraria a mão de quem abre.
        if view.turn != 0 { view.openingTile = nil }
        let shown = view.phase == .over ? view.hands.flatMap { $0 } : view.hands[0]
        let seen = Set(shown + view.line.placed.map(\.tile))
        var random = SeededGenerator(seed: 0)
        var hidden = random.shuffled(DominoTile.all.filter { !seen.contains($0) })
        if view.phase == .play {
            for other in view.hands.indices.dropFirst() {
                let count = view.hands[other].count
                view.hands[other] = Array(hidden.suffix(count))
                hidden.removeLast(count)
            }
        }
        view.stock = hidden
        return view
    }

    public static func isIntermission(_ state: DominoState) -> Bool { state.phase == .over && state.winner == nil }
}

extension DominoState {
    /// A mesma mesa, contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        let count = options.seatCount
        func seat(_ old: Int) -> Int { (old - viewer + count) % count }
        var next = self
        next.hands = hands.rotated(from: viewer)
        next.line.placed = line.placed.map { .init(tile: $0.tile, left: $0.left, seat: seat($0.seat)) }
        next.turn = seat(turn)
        next.events = events.map { .init(seat: seat($0.seat), action: $0.action, ends: $0.ends, points: $0.points) }
        let teams = scores.count
        next.scores = scores.rotated(from: viewer % teams)
        next.result = result.map {
            .init(kind: $0.kind, team: $0.team.map { ($0 + teams - viewer % teams) % teams }, seat: seat($0.seat), points: $0.points,
                  pips: $0.pips.rotated(from: viewer))
        }
        return next
    }
}
