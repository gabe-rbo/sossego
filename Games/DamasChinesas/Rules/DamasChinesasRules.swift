import SuiteCore

public enum DamasChinesasRules: MultiplayerRules {
    public static let rulesVersion = 1

    public enum Starter: String, CaseIterable, Codable, Hashable, Sendable {
        case first, random
    }

    public struct Options: Codable, Hashable, Sendable {
        /// 2, 3, 4 ou 6.
        public var players = 2
        /// Cada um com quem está na ponta oposta. Só com 4 ou 6 jogadores.
        public var hasTeams = false
        /// Peças de cada um: 10 ou, só com 2 jogadores, 15.
        public var pieces = 10
        /// Pular por cima de uma peça distante, caindo à mesma distância do outro lado.
        public var hasLongHops = false
        /// Terminar a jogada em uma ponta que não é a sua nem o seu destino.
        public var canRestAnywhere = false
        /// Tirar do destino uma peça que já chegou.
        public var canLeaveGoal = false
        /// O destino cheio conta mesmo com peças dos outros, desde que haja ao menos uma da pessoa.
        public var countsBlockedGoal = true
        /// `.person`: todos os lugares são de pessoas neste Mac.
        public var opponent = Opponent.computer(.casual)
        public var starter = Starter.first

        public init() {}

        /// As mesmas opções sem combinações impossíveis.
        public var valid: Options {
            var options = self
            if ![2, 3, 4, 6].contains(players) { options.players = 2 }
            if options.players < 4 { options.hasTeams = false }
            options.pieces = options.players == 2 && pieces == 15 ? 15 : 10
            return options
        }
    }

    public struct Move: Codable, Equatable, Hashable, Sendable {
        public let from, to: Int

        public init(from: Int, to: Int) {
            self.from = from
            self.to = to
        }
    }

    public typealias State = StarState
    public typealias Observation = StarState

    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) -> State {
        var random = SeededGenerator(seed: seed)
        let options = options.valid
        return StarState(options: options, starter: options.starter == .random ? random.int(below: options.players) : 0)
    }

    public static func applying(_ move: Move, to state: State) -> State? { state.applying(move) }

    public static func status(of state: State) -> GameStatus {
        switch state.ending {
        case nil: .playing
        case .draw: .finished(.draw)
        case .won(let seats): .finished(.won(by: seats.map(Seat.init)))
        }
    }

    public static func seatToMove(in state: State) -> Seat? { state.ending == nil ? Seat(state.turn) : nil }
    /// Nada é escondido.
    public static func observation(of state: State, for seat: Seat) -> StarState { state }
}
