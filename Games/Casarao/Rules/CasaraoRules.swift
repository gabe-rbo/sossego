import SuiteCore

public enum CasaraoRules: MultiplayerRules {
    public typealias Options = CasaraoOptions

    public enum Move: Codable, Equatable, Hashable, Sendable {
        case go(Place)
        case stay
        /// No cômodo em que se está.
        case ask(Clue, Clue)
        case show(Clue)
        case accuse(Theory)
        case end
    }

    /// A mesa como um lugar a vê.
    public struct Observation: Sendable {
        public let seat: Int
        public let table: State
    }

    public static let rulesVersion = 1
    public static let defaultOptions = CasaraoOptions()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        struct InvalidOptions: Error {}
        guard Options.playerRange.contains(options.players) else { throw InvalidOptions() }
        return State(options: options, seed: seed)
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        return next.apply(move) ? next : nil
    }

    public static func status(of state: State) -> GameStatus {
        state.winner.map { .finished(.won(by: [Seat($0)])) } ?? .playing
    }

    /// Andar não mostra nada. Perguntar, mostrar, acusar e rolar os dados do próximo mostram.
    public static func reveals(_ move: Move, from _: State, to _: State) -> Bool {
        switch move {
        case .go, .stay: false
        default: true
        }
    }

    public static func seatToMove(in state: State) -> Seat? { state.decider.map(Seat.init) }

    public static func observation(of state: State, for seat: Seat) -> Observation {
        Observation(seat: seat.index, table: state.redacted(for: seat.index))
    }

    /// Todas as jogadas legais, em ordem fixa. Acusações, que são 324, ficam de fora.
    public static func legalMoves(in state: State) -> [Move] {
        switch state.phase {
        case .walk:
            let found = state.destinations()
            let halls = House.size.points.map(Place.hall), rooms = (0..<9).map(Place.room)
            return [.stay] + (rooms + halls).filter(found.contains).map(Move.go)
        case .ask: return Clue.suspects.flatMap { suspect in Clue.tools.map { .ask(suspect, $0) } } + [.end]
        case .answer(let seat): return state.answers(of: seat).map(Move.show)
        case .close: return [.end]
        case .over: return []
        }
    }
}
