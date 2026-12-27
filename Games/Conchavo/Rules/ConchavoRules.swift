import SuiteCore

public enum ConchavoRules: MultiplayerRules {
    public typealias Options = ConchavoOptions

    public enum Move: Codable, Equatable, Hashable, Sendable {
        case act(Action, on: Int? = nil)
        case pass
        case challenge
        case block
        /// Posição, na mão, do aliado que se perde.
        case lose(Int)
        /// Posição, na mão, da carta que se troca pela que a cartomante viu. `nil` devolve a que viu.
        case keep(Int?)
    }

    /// A mesa como um lugar a vê: as mãos dos outros, o monte e os sorteios não estão nela.
    public struct Observation: Sendable {
        public let seat: Int
        public let table: State
        public let deckCount: Int
    }

    public static let rulesVersion = 1
    public static let defaultOptions = ConchavoOptions()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        struct InvalidOptions: Error {}
        guard options.isValid else { throw InvalidOptions() }
        var random = SeededGenerator(seed: seed)
        var deck = random.shuffled(Role.allCases.flatMap { Array(repeating: Int8($0.rawValue), count: options.copies) })
        let hands = (0..<options.players).map { _ in Hand([deck.removeLast(), deck.removeLast()]) }
        let turn = random.int(below: options.players)
        var coins = Array(repeating: options.startingCoins, count: options.players)
        if options.players == 2, options.handicapsStarter { coins[turn] = max(0, coins[turn] - 1) }
        let zeros = Array(repeating: Int16(0), count: options.players)
        return State(
            options: options, random: random, deck: deck, hands: hands,
            fallen: Array(repeating: 0, count: Role.allCases.count * options.players), coins: coins, turn: turn,
            claimed: Array(repeating: 0, count: options.players), chances: zeros, doubts: zeros, caught: zeros)
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        return next.apply(move) ? next : nil
    }

    public static func status(of state: State) -> GameStatus {
        state.phase == .over ? .finished(.won(by: state.alive.map(Seat.init))) : .playing
    }

    /// Tudo o que os outros fazem conta alguma coisa ao jogador, até deixar passar. As jogadas dele revelam quando
    /// alguém mostra uma carta ou sai uma do monte.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        old.decider != 0 || old.deck != new.deck || (1..<old.hands.count).contains { old.hands[$0] != new.hands[$0] }
            || move == .challenge
    }

    public static func seatToMove(in state: State) -> Seat? { state.decider.map(Seat.init) }

    public static func observation(of state: State, for seat: Seat) -> Observation {
        var table = state
        table.random = SeededGenerator(seed: 0)
        table.deck = []
        for other in table.hands.indices where other != seat.index {
            for index in 0..<table.hands[other].count { table.hands[other][index] = Hand.unknown }
        }
        if state.turn != seat.index, table.drawn >= 0 { table.drawn = Hand.unknown }
        return Observation(seat: seat.index, table: table, deckCount: state.deck.count)
    }

    /// Todas as jogadas legais, em ordem fixa.
    public static func legalMoves(in state: State) -> [Move] {
        switch state.phase {
        case .act:
            Action.allCases.flatMap { action -> [Move] in
                let targets: [Int?] = action.needsTarget ? state.hands.indices.map { $0 } : [nil]
                return targets.filter { state.canAct(action, on: $0) }.map { .act(action, on: $0) }
            }
        case .challengeAction, .challengeBlock: [.pass, .challenge]
        case .block: [.pass, .block]
        case .lose(let seat, _): (0..<state.hands[seat].count).map { .lose($0) }
        case .fortune: [.keep(nil)] + (0..<state.hands[state.turn].count).map { .keep($0) }
        case .over: []
        }
    }
}
