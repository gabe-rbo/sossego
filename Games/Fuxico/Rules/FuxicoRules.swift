import SuiteCore

/// Cada um costura a sua colcha com fuxicos tirados dos cestos da mesa. O que não cabe cai no chão e custa pontos.
public enum FuxicoRules: MultiplayerRules {
    public typealias State = FuxicoState
    public typealias Observation = FuxicoTable

    public struct Options: Codable, Hashable, Sendable {
        /// De dois a quatro, contando a pessoa.
        public var players: Int
        /// Fileiras completas que acabam a partida: uma na normal, duas na longa.
        public var goal: Int
        public var level: ComputerLevel

        public init(players: Int = 2, goal: Int = 1, level: ComputerLevel = .casual) {
            self.players = players
            self.goal = goal
            self.level = level
        }
    }

    /// Pega todos os fuxicos de uma cor em um cesto.
    public struct Move: Codable, Hashable, Sendable {
        /// O último, `FuxicoTable.center`, é o centro da mesa.
        public var basket: Int
        public var color: Int
        /// Linha de 0 a 4, ou `floor`.
        public var row: Int
        public static let floor = 5

        public init(basket: Int, color: Int, row: Int) {
            self.basket = basket
            self.color = color
            self.row = row
        }
    }

    public struct InvalidOptions: Error {}

    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> FuxicoState {
        guard (2...4).contains(options.players), (1...2).contains(options.goal) else { throw InvalidOptions() }
        return FuxicoState(options: options, seed: seed)
    }

    public static func applying(_ move: Move, to state: FuxicoState) -> FuxicoState? { state.applying(move) }

    public static func status(of state: FuxicoState) -> GameStatus {
        guard let winners = state.winners else { return .playing }
        return .finished(winners.count == state.options.players ? .draw : .won(by: winners.map { Seat($0) }))
    }

    /// Uma rodada nova mostra os cestos sorteados.
    public static func reveals(_ move: Move, from old: FuxicoState, to new: FuxicoState) -> Bool {
        old.table.round != new.table.round
    }

    public static func seatToMove(in state: FuxicoState) -> Seat? { state.table.isOver ? nil : Seat(state.table.turn) }

    /// Só a mesa: o gerador dos próximos sorteios fica de fora.
    public static func observation(of state: FuxicoState, for seat: Seat) -> FuxicoTable { state.table }
}

public struct FuxicoState: Codable, Equatable, Sendable {
    public struct Taken: Codable, Equatable, Sendable {
        public let seat: Int
        public let move: FuxicoRules.Move
        public let count: Int
        /// Pegou também o dedal.
        public let tookThimble: Bool
    }

    public let options: FuxicoRules.Options
    public private(set) var table: FuxicoTable
    private var random: SeededGenerator
    public private(set) var lastTaken: Taken?
    /// O que cada lugar costurou no fim da rodada anterior; vazio na primeira.
    public private(set) var lastSewing: [FuxicoSewing] = []

    init(options: FuxicoRules.Options, seed: UInt64) {
        self.options = options
        var random = SeededGenerator(seed: seed)
        table = FuxicoTable(players: options.players, goal: options.goal)
        table.setStarter(random.int(below: options.players))
        table.deal { random.int(below: $0) }
        self.random = random
    }

    /// Os lugares com mais pontos. Empate se resolve pelas fileiras completas; se continuar, dividem a vitória.
    public var winners: [Int]? {
        guard table.isOver else { return nil }
        let ranks = (0..<options.players).map { table.score($0) * 10 + table.fullRows($0) }, best = ranks.max()!
        return ranks.indices.filter { ranks[$0] == best }
    }

    /// Bônus do fim da partida de um lugar: fileiras, colunas e cores completas.
    public func bonuses(_ seat: Int) -> (rows: Int, columns: Int, colors: Int) {
        (table.fullRows(seat), table.fullColumns(seat), table.fullColors(seat))
    }

    public func canPlay(_ move: FuxicoRules.Move) -> Bool { table.canTake(move.basket, move.color, to: move.row) }

    func applying(_ move: FuxicoRules.Move) -> FuxicoState? {
        guard canPlay(move) else { return nil }
        var next = self
        next.lastTaken = Taken(
            seat: table.turn, move: move, count: table.count(move.basket, move.color),
            tookThimble: move.basket == table.center && table.hasThimble)
        next.table.take(move.basket, move.color, to: move.row)
        if next.table.isRoundOver {
            next.lastSewing = next.table.sew()
            if !next.table.isOver {
                var random = random
                next.table.deal { random.int(below: $0) }
                next.random = random
            }
        }
        return next
    }
}
