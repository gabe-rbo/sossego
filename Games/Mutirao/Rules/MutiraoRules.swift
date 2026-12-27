import SuiteCore

public enum MutiraoRules: MultiplayerRules {
    public typealias Options = MutiraoOptions

    public enum Move: Codable, Equatable, Hashable, Sendable {
        /// Pelas ligações do mapa.
        case drive(City)
        /// Gasta a carta do destino.
        case fly(City)
        /// Gasta a carta de onde se está.
        case charter(City)
        /// De posto a posto.
        case shuttle(City)
        /// O piloto, com qualquer carta de cidade.
        case lift(City, Card)
        case build
        case treat(Disease)
        case give(Card, Int)
        case take(Card, Int)
        case cure(Disease)
        case aid(Aid, City?)
        /// Termina as ações e compra duas cartas.
        case draw
        case discard(Card)
        case infect
    }

    /// O que todos à mesa sabem. As mãos são abertas; só a ordem dos montes é segredo.
    public struct Observation: Sendable {
        public let table: State
    }

    public static let rulesVersion = 1
    public static let defaultOptions = MutiraoOptions()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        struct InvalidOptions: Error {}
        guard options.isValid else { throw InvalidOptions() }
        return State(options: options, seed: seed)
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        return next.apply(move) ? next : nil
    }

    public static func status(of state: State) -> GameStatus {
        switch state.ending {
        case nil: .playing
        case .won: .finished(.won(by: (0..<state.players).map(Seat.init)))
        default: .finished(.lost)
        }
    }

    /// Só comprar e o contágio mostram algo. O resto da vez pode ser refeito à vontade.
    public static func reveals(_ move: Move, from _: State, to _: State) -> Bool { move == .draw || move == .infect }

    public static func seatToMove(in state: State) -> Seat? {
        guard let seat = state.decider else { return nil }
        return Seat(state.options.partners == .person ? 0 : seat)
    }

    public static func observation(of state: State, for _: Seat) -> Observation { Observation(table: state.redacted()) }

    /// Todas as jogadas legais, em ordem fixa.
    public static func legalMoves(in state: State) -> [Move] {
        guard let seat = state.decider else { return [] }
        let hand = state.hands[seat], here = state.places[seat]
        var moves: [Move] = []
        if state.phase == .act {
            if state.actions > 0 {
                let reach = state.roles[seat] == .driver ? 2 : 1
                moves += City.all.filter { (1...reach).contains(here.distance(to: $0)) }.map(Move.drive)
                moves += hand.compactMap(\.city).filter { $0 != here }.map(Move.fly)
                if hand.contains(Card(here)) { moves += City.all.filter { $0 != here }.map(Move.charter) }
                if state.hasPost(here) { moves += state.posts.filter { $0 != here }.map(Move.shuttle) }
                if state.roles[seat] == .pilot {
                    moves += hand.filter { $0.city != nil }.flatMap { card in City.all.filter { $0 != here }.map { .lift($0, card) } }
                }
                if !state.hasPost(here), state.postsLeft > 0, state.roles[seat] == .builder || hand.contains(Card(here)) { moves.append(.build) }
                moves += Disease.allCases.filter { state.cases($0, in: here) > 0 }.map(Move.treat)
                for other in 0..<state.players where other != seat && state.places[other] == here {
                    moves += hand.filter { state.canHand($0, from: seat, to: other) }.map { .give($0, other) }
                    moves += state.hands[other].filter { state.canHand($0, from: other, to: seat) }.map { .take($0, other) }
                }
                if state.hasPost(here) {
                    moves += Disease.allCases.filter {
                        state.remedies[$0.rawValue] == .none && state.cards($0, of: seat).count >= state.cardsNeeded(by: seat)
                    }.map(Move.cure)
                }
            }
            moves.append(.draw)
        }
        if case .discard = state.phase { moves += hand.map(Move.discard) }
        if state.phase == .infect { moves.append(.infect) }
        for aid in hand.compactMap(\.aid) {
            switch aid {
            case .ride: moves += City.all.filter { $0 != here }.map { .aid(.ride, $0) }
            case .grant: if state.postsLeft > 0 { moves += City.all.filter { !state.hasPost($0) }.map { .aid(.grant, $0) } }
            case .vaccine: moves += state.threatDiscard.sorted { $0.rawValue < $1.rawValue }.map { .aid(.vaccine, $0) }
            case .calm: if !state.isCalm { moves.append(.aid(.calm, nil)) }
            case .shift: if seat == state.turn, !state.hasDrawn { moves.append(.aid(.shift, nil)) }
            }
        }
        return moves
    }
}
