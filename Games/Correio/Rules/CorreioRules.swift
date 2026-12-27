import SuiteCore

public enum CorreioRules: MultiplayerRules {
    public typealias Options = CorreioOptions

    public enum Move: Codable, Equatable, Hashable, Sendable {
        case play(Guest, on: Int? = nil, guess: Guest? = nil)
        case nextRound
    }

    /// A mesa como um lugar a vê: nem as mãos dos outros, nem o monte, nem o que os outros sabem.
    public struct Observation: Sendable {
        public let seat: Int
        public let table: State
        public let deckCount: Int
    }

    public static let rulesVersion = 1
    public static let defaultOptions = CorreioOptions()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        struct InvalidOptions: Error {}
        guard Options.playerRange.contains(options.players) else { throw InvalidOptions() }
        var random = SeededGenerator(seed: seed)
        let starter = random.int(below: options.players)
        var state = State(options: options, random: random, wins: Array(repeating: 0, count: options.players))
        state.deal(from: starter)
        return state
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        return next.apply(move) ? next : nil
    }

    public static func status(of state: State) -> GameStatus {
        guard state.phase == .over else { return .playing }
        let most = state.wins.max()!
        return .finished(.won(by: state.wins.indices.filter { state.wins[$0] == most }.map(Seat.init)))
    }

    /// Cada jogada faz alguém comprar uma carta ou mostra alguma coisa.
    public static func reveals(_: Move, from _: State, to _: State) -> Bool { true }

    /// Entre as rodadas, espera a pessoa ver as cartas.
    public static func seatToMove(in state: State) -> Seat? {
        switch state.phase {
        case .play: Seat(state.turn)
        case .roundOver: Seat(0)
        case .over: nil
        }
    }

    public static func observation(of state: State, for seat: Seat) -> Observation {
        var table = state
        let me = seat.index
        table.random = SeededGenerator(seed: 0)
        table.deck = []
        guard state.phase == .play else { return Observation(seat: me, table: table, deckCount: state.deck.count) }
        table.aside = State.unknown
        if state.turn != me { table.drawn = State.unknown }
        for other in table.hands.indices where other != me {
            if table.hands[other] != 0 { table.hands[other] = State.unknown }
            // Que alguém conhece a minha carta eu sei, porque foi à vista de todos.
            for owner in table.hands.indices where owner != me { table.known[other * table.players + owner] = 0 }
        }
        return Observation(seat: me, table: table, deckCount: state.deck.count)
    }

    /// Todas as jogadas legais, em ordem fixa.
    public static func legalMoves(in state: State) -> [Move] {
        switch state.phase {
        case .over: return []
        case .roundOver: return [.nextRound]
        case .play: break
        }
        let mine = state.hands[state.turn], drawn = state.drawn
        var moves: [Move] = []
        for card in mine == drawn ? [mine] : [min(mine, drawn), max(mine, drawn)] {
            guard let guest = Guest(rawValue: Int(card)) else { continue }
            let other = card == drawn ? mine : drawn
            if other == 7, card == 5 || card == 6 { continue }
            let targets = state.targets(of: guest)
            if targets.isEmpty { moves.append(.play(guest)) }
            for target in targets {
                if guest == .gossip {
                    for guess in Guest.allCases.dropFirst() { moves.append(.play(guest, on: target, guess: guess)) }
                } else {
                    moves.append(.play(guest, on: target))
                }
            }
        }
        return moves
    }
}
