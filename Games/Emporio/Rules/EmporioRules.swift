import SuiteCore

/// Junte mercadorias, compre produtos que rendem mercadorias e faça a fama do seu empório.
public enum EmporioRules: MultiplayerRules {
    public typealias State = EmporioState
    public typealias Observation = EmporioTable

    public struct Options: Codable, Hashable, Sendable {
        /// De dois a quatro, contando a pessoa.
        public var players: Int
        /// Fama que encerra a partida.
        public var goal: Int
        public var level: ComputerLevel

        public init(players: Int = 2, goal: Int = 16, level: ComputerLevel = .casual) {
            self.players = players
            self.goal = goal
            self.level = level
        }
    }

    public enum Move: Codable, Hashable, Sendable {
        /// Leva mercadorias; `returning` devolve o que passar de dez.
        case take(Goods, returning: Goods)
        /// Compra do centro ou das próprias encomendas.
        case buy(Int)
        /// Guarda uma carta do centro e ganha um vale.
        case order(Int, returning: Goods)
        /// Guarda a carta de cima de um monte, sem mostrar aos outros.
        case orderTop(Int, returning: Goods)
        /// Só quando não há mais nada a fazer.
        case pass
    }

    public struct InvalidOptions: Error {}

    public static let goals = [12, 16, 20]
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> EmporioState {
        guard (2...4).contains(options.players), goals.contains(options.goal) else { throw InvalidOptions() }
        return EmporioState(options: options, seed: seed)
    }

    public static func applying(_ move: Move, to state: EmporioState) -> EmporioState? { state.applying(move) }

    public static func status(of state: EmporioState) -> GameStatus {
        guard state.table.isOver else { return .playing }
        let winners = state.table.winners
        return .finished(winners.count == state.options.players ? .draw : .won(by: winners.map { Seat($0) }))
    }

    /// Uma carta saiu do monte, ou alguém mostrou uma encomenda secreta ao comprá-la.
    public static func reveals(_ move: Move, from old: EmporioState, to new: EmporioState) -> Bool {
        if case .buy(let card) = move, old.table.shops[old.table.turn].orders.contains(where: { $0.card == card && $0.isSecret }) {
            return true
        }
        return old.table.deckCounts != new.table.deckCounts || new.table.isOver
    }

    public static func seatToMove(in state: EmporioState) -> Seat? { state.table.isOver ? nil : Seat(state.table.turn) }

    /// A mesa sem os montes e sem as encomendas secretas dos outros.
    public static func observation(of state: EmporioState, for seat: Seat) -> EmporioTable { state.seen(by: seat.index) }
}

public struct EmporioState: Codable, Equatable, Sendable {
    public struct Played: Codable, Equatable, Sendable {
        public let seat: Int
        public let move: EmporioRules.Move
        /// O freguês que chegou com esta jogada.
        public let guest: Int?
    }

    public let options: EmporioRules.Options
    /// A mesa completa, com todas as encomendas. Para mostrar na tela, use `seen(by:)`.
    let table: EmporioTable
    /// Os três montes, com a próxima carta no fim.
    private let decks: [[Int]]
    /// A última jogada de cada lugar.
    public let lastPlayed: [Played?]

    init(options: EmporioRules.Options, seed: UInt64) {
        self.options = options
        var random = SeededGenerator(seed: seed)
        var table = EmporioTable(players: options.players, goal: options.goal)
        var decks = (0..<3).map { tier in EmporioCard.all.filter { $0.tier == tier }.map(\.id).shuffled(using: &random) }
        for slot in 0..<12 { table.market[slot] = decks[slot / 4].removeLast() }
        table.deckCounts = decks.map(\.count)
        table.guests = Array(EmporioGuest.all.map(\.id).shuffled(using: &random).prefix(options.players + 1))
        self.table = table
        self.decks = decks
        lastPlayed = Array(repeating: nil, count: options.players)
    }

    private init(options: EmporioRules.Options, table: EmporioTable, decks: [[Int]], lastPlayed: [Played?]) {
        self.options = options
        self.table = table
        self.decks = decks
        self.lastPlayed = lastPlayed
    }

    public var isOver: Bool { table.isOver }
    public var winners: [Int]? { table.isOver ? table.winners : nil }

    /// O que este lugar pode ver. No fim da partida, tudo.
    public func seen(by seat: Int) -> EmporioTable {
        guard !table.isOver else { return table }
        var seen = table
        for other in seen.shops.indices where other != seat {
            for index in seen.shops[other].orders.indices where seen.shops[other].orders[index].isSecret {
                seen.shops[other].orders[index].card = nil
            }
        }
        return seen
    }

    public func canPlay(_ move: EmporioRules.Move) -> Bool { table.isLegal(move) }

    func applying(_ move: EmporioRules.Move) -> EmporioState? {
        guard table.isLegal(move) else { return nil }
        var table = table, decks = decks, lastPlayed = lastPlayed
        let seat = table.turn, guests = table.shops[seat].guests.count
        table.play(move) { decks[$0].removeLast() }
        let mine = table.shops[seat].guests
        lastPlayed[seat] = Played(seat: seat, move: move, guest: mine.count > guests ? mine.last : nil)
        return EmporioState(options: options, table: table, decks: decks, lastPlayed: lastPlayed)
    }

    /// Cartas em cada monte, para testes.
    var deckSizes: [Int] { decks.map(\.count) }
}
