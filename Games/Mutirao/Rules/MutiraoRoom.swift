import SuiteCore

extension MutiraoRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { options.players }

    public static func roomOptions(_ options: Options) -> Options {
        var options = options
        options.partners = .computer
        return options
    }

    public static func seating(_ people: Set<Int>, in state: State) -> State? {
        guard state.people != people else { return nil }
        var next = state
        next.people = people
        return next
    }

    public static func view(of state: State, for seat: Seat) -> State { state.redacted().turned(to: seat.index) }

    public static func tableMove(_ move: Move, from seat: Seat, in state: State) -> Move {
        move.seats { ($0 + seat.index) % state.players }
    }

    public static func shownMove(_ move: Move, by _: Seat, to viewer: Seat, in state: State) -> Move {
        move.seats { ($0 - viewer.index + state.players) % state.players }
    }

    /// As ações não dependem de nada escondido.
    public static func isPredictable(_ move: Move, in view: State) -> Bool { !reveals(move, from: view, to: view) }
}

extension MutiraoRules.Move {
    fileprivate func seats(_ change: (Int) -> Int) -> Self {
        switch self {
        case .give(let card, let seat): .give(card, change(seat))
        case .take(let card, let seat): .take(card, change(seat))
        default: self
        }
    }
}

extension MutiraoRules.State {
    /// A mesma mesa, com os montes em uma ordem fixa que não conta nada: as cidades de cada camada em ordem, a epidemia de cada
    /// parte no fundo dela, e as cartas que faltam em ordem pelo monte todo, porque ninguém sabe em que parte estão.
    func redacted() -> Self {
        var next = self
        next.random = SeededGenerator(seed: 0)
        next.threats = threatLayers.reversed().flatMap { $0 }
        next.deck = arranged(deck.filter { $0 != .epidemic }.sorted { $0.rawValue < $1.rawValue }) { _ in 0 }
        return next
    }

    /// Uma ordem possível dos montes, sorteada entre todas as que combinam com o que se sabe.
    func imagined(_ random: inout SeededGenerator) -> Self {
        var next = self
        next.random = SeededGenerator(seed: random.next())
        next.threats = threatLayers.reversed().flatMap { random.shuffled($0) }
        next.deck = arranged(random.shuffled(deck.filter { $0 != .epidemic }.sorted { $0.rawValue < $1.rawValue })) { random.int(below: $0) }
        return next
    }

    /// O monte refeito com estas cartas e a epidemia de cada parte onde `place` disser, contando do fundo da parte.
    private func arranged(_ cards: [Card], epidemicAt place: (Int) -> Int) -> [Card] {
        var stack: [Card] = [], rest = cards[...]
        for (index, size) in piles.enumerated().reversed() {
            let hasEpidemic = index > 0 || topPile.hasEpidemic
            var part = Array(rest.prefix(hasEpidemic ? size - 1 : size))
            rest = rest.dropFirst(part.count)
            if hasEpidemic { part.insert(.epidemic, at: place(size)) }
            stack += part
        }
        return stack
    }

    /// Contada a partir de outro lugar.
    fileprivate func turned(to viewer: Int) -> Self {
        guard viewer != 0 else { return self }
        func seat(_ old: Int) -> Int { (old - viewer + players) % players }
        var next = self
        next.roles = roles.rotated(from: viewer)
        next.places = places.rotated(from: viewer)
        next.hands = hands.rotated(from: viewer)
        next.turn = seat(turn)
        next.people = Set(people.map(seat))
        if case .discard(let old) = phase { next.phase = .discard(seat(old)) }
        next.log = log.map { event in
            switch event {
            case .moved(let who, let city, let way): .moved(seat(who), city, way)
            case .built(let who, let city): .built(seat(who), city)
            case .treated(let who, let city, let disease, let count): .treated(seat(who), city, disease, count)
            case .gave(let giver, let other, let card): .gave(seat(giver), to: seat(other), card)
            case .cured(let who, let disease): .cured(seat(who), disease)
            case .aided(let who, let aid, let city): .aided(seat(who), aid, city)
            case .drew(let who, let cards): .drew(seat(who), cards)
            case .discarded(let who, let card): .discarded(seat(who), card)
            case .erased, .epidemic, .infected, .spared, .outbreak: event
            }
        }
        return next
    }
}
