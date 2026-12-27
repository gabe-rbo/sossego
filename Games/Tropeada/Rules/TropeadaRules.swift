import SuiteCore

/// Junte cargas, abra trilhas com a sua tropa e ligue as vilas das encomendas.
public enum TropeadaRules: MultiplayerRules {
    public typealias State = TropeadaState
    public typealias Observation = TropeadaTable

    public struct Options: Codable, Hashable, Sendable {
        /// De dois a quatro, contando a pessoa.
        public var players: Int
        /// Mulas de cada um: menos mulas, partida mais curta.
        public var mules: Int
        /// Pontos para a maior tropeada.
        public var hasTrailBonus: Bool
        public var level: ComputerLevel

        public init(players: Int = 2, mules: Int = 30, hasTrailBonus: Bool = true, level: ComputerLevel = .casual) {
            self.players = players
            self.mules = mules
            self.hasTrailBonus = hasTrailBonus
            self.level = level
        }
    }

    public enum Move: Codable, Hashable, Sendable {
        case drawDeck
        /// Uma das cinco cartas abertas.
        case drawOpen(Int)
        /// Abre uma trilha pagando com estas cartas.
        case open(Int, Load)
        /// Pede três encomendas novas.
        case askOrders
        /// Fica com estas, em ordem crescente; as outras voltam para o fundo do monte.
        case keep([Int])
        /// Só quando não há mais nada a fazer.
        case pass
    }

    public struct InvalidOptions: Error {}

    public static let muleCounts = [20, 30, 36]
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> TropeadaState {
        guard (2...4).contains(options.players), muleCounts.contains(options.mules) else { throw InvalidOptions() }
        return TropeadaState(options: options, seed: seed)
    }

    public static func applying(_ move: Move, to state: TropeadaState) -> TropeadaState? { state.applying(move) }

    public static func status(of state: TropeadaState) -> GameStatus {
        guard let winners = state.winners else { return .playing }
        return .finished(winners.count == state.options.players ? .draw : .won(by: winners.map { Seat($0) }))
    }

    /// Tudo mostra uma carta nova, menos abrir uma trilha com a própria mão (o lugar 0 é o da pessoa) e guardar encomendas.
    public static func reveals(_ move: Move, from old: TropeadaState, to new: TropeadaState) -> Bool {
        if new.isOver { return true }
        switch move {
        case .open: return old.table.turn != 0 || old.table.market != new.table.market
        case .drawDeck, .drawOpen, .askOrders: return true
        case .keep: return new.table.phase != .turn
        case .pass: return false
        }
    }

    public static func seatToMove(in state: TropeadaState) -> Seat? { state.isOver ? nil : Seat(state.table.turn) }

    /// A mesa sem os montes e sem as mãos, encomendas e escolhas dos outros.
    public static func observation(of state: TropeadaState, for seat: Seat) -> TropeadaTable { state.seen(by: seat.index) }
}

public struct TropeadaState: Codable, Equatable, Sendable {
    /// O que cada um fez por último, com o que a mesa pode saber.
    public struct Played: Codable, Equatable, Sendable {
        public enum Deed: Codable, Equatable, Sendable {
            /// Cartas pegas nesta vez; `nil` é uma tirada do monte.
            case drew([Int?])
            case opened(Int, Load)
            case kept(Int)
            case passed
        }

        public let deed: Deed
    }

    /// As contas do fim de um tropeiro.
    public struct Score: Equatable, Sendable {
        public let trails: Int
        public let done: [Int]
        public let missed: [Int]
        public let longest: Int
        public let bonus: Int

        public var orders: Int {
            done.reduce(0) { $0 + TropeadaMap.orders[$1].points } - missed.reduce(0) { $0 + TropeadaMap.orders[$1].points }
        }

        public var total: Int { trails + orders + bonus }
    }

    public let options: TropeadaRules.Options
    /// A mesa completa. Para mostrar na tela, use `seen(by:)`.
    private(set) var table: TropeadaTable
    /// Montes, com a próxima carta no fim.
    private var deck: [Int]
    private var orderDeck: [Int]
    private var random: SeededGenerator
    public private(set) var lastPlayed: [Played?]

    init(options: TropeadaRules.Options, seed: UInt64) {
        self.options = options
        var random = SeededGenerator(seed: seed)
        var deck = (0...Load.lead).flatMap { Array(repeating: $0, count: TropeadaTable.deck[$0]) }.shuffled(using: &random)
        var players = Array(repeating: TropeadaPlayer(mules: options.mules), count: options.players)
        for seat in players.indices {
            for _ in 0..<4 { players[seat].hand![deck.removeLast()] += 1 }
            players[seat].handCount = 4
        }
        // Uma encomenda longa e três curtas para cada um; as longas que sobram saem do jogo.
        var long = TropeadaMap.orders.indices.filter { TropeadaMap.orders[$0].isLong }.shuffled(using: &random)
        var short = TropeadaMap.orders.indices.filter { !TropeadaMap.orders[$0].isLong }.shuffled(using: &random)
        var offers: [[Int]] = []
        for _ in players.indices { offers.append(([long.removeLast()] + (0..<3).map { _ in short.removeLast() }).sorted()) }
        firstOffers = offers
        table = TropeadaTable(
            players: players, owners: Array(repeating: nil, count: TropeadaMap.trails.count),
            market: Array(repeating: nil, count: 5), deckCount: deck.count, orderDeckCount: short.count,
            phase: .choosing(offer: offers[0], count: 4, keep: 2))
        self.deck = deck
        orderDeck = short
        self.random = random
        lastPlayed = Array(repeating: nil, count: options.players)
        refill()
    }

    /// As encomendas do começo, enquanto alguém ainda não escolheu.
    private var firstOffers: [[Int]]

    public var isOver: Bool { table.isOver }

    /// O que este lugar pode ver. No fim da partida, tudo.
    public func seen(by seat: Int) -> TropeadaTable {
        guard !table.isOver else { return table }
        var seen = table
        for other in seen.players.indices where other != seat {
            seen.players[other].hand = nil
            seen.players[other].orders = nil
        }
        if table.turn != seat, case let .choosing(_, count, keep) = table.phase {
            seen.phase = .choosing(offer: nil, count: count, keep: keep)
        }
        return seen
    }

    /// Só faz sentido para quem está na vez.
    public func canPlay(_ move: TropeadaRules.Move) -> Bool { table.isLegal(move) }

    // MARK: Jogada

    func applying(_ move: TropeadaRules.Move) -> TropeadaState? {
        guard table.isLegal(move) else { return nil }
        var next = self
        next.play(move)
        return next
    }

    private mutating func play(_ move: TropeadaRules.Move) {
        let seat = table.turn
        table.passes = move == .pass ? table.passes + 1 : 0
        switch move {
        case .drawDeck:
            let card = draw()!
            table.players[seat].hand![card] += 1
            table.players[seat].handCount += 1
            refill()
            finishDraw(nil, isWholeTurn: false)
        case .drawOpen(let slot):
            let card = table.market[slot]!
            table.market[slot] = nil
            table.players[seat].hand![card] += 1
            table.players[seat].handCount += 1
            table.players[seat].shown[card] += 1
            refill()
            finishDraw(card, isWholeTurn: card == Load.lead)
        case let .open(trail, payment):
            table.pay(trail, payment)
            refill()
            lastPlayed[seat] = Played(deed: .opened(trail, payment))
            endTurn()
        case .askOrders:
            let offer = (0..<min(3, orderDeck.count)).map { _ in orderDeck.removeLast() }.sorted()
            table.orderDeckCount = orderDeck.count
            table.phase = .choosing(offer: offer, count: offer.count, keep: 1)
        case .keep(let orders):
            guard case let .choosing(offer?, _, _) = table.phase else { return }
            let back = offer.filter { !orders.contains($0) }
            // As longas recusadas no começo saem do jogo.
            orderDeck.insert(contentsOf: back.filter { firstOffers.isEmpty || !TropeadaMap.orders[$0].isLong }, at: 0)
            table.orderDeckCount = orderDeck.count
            table.players[seat].orders! += orders
            table.players[seat].orderCount += orders.count
            lastPlayed[seat] = Played(deed: .kept(orders.count))
            if firstOffers.isEmpty {
                endTurn()
            } else if seat + 1 < firstOffers.count {
                table.turn += 1
                table.phase = .choosing(offer: firstOffers[seat + 1], count: 4, keep: 2)
            } else {
                firstOffers = []
                table.turn = 0
                table.phase = .turn
            }
        case .pass:
            lastPlayed[seat] = Played(deed: .passed)
            endTurn()
        }
    }

    private mutating func finishDraw(_ card: Int?, isWholeTurn: Bool) {
        let seat = table.turn
        if table.phase == .secondDraw, case .drew(let first)? = lastPlayed[seat]?.deed {
            lastPlayed[seat] = Played(deed: .drew(first + [card]))
            endTurn()
            return
        }
        lastPlayed[seat] = Played(deed: .drew([card]))
        table.phase = .secondDraw
        let hasSecond = table.canDrawDeck || table.market.indices.contains { table.canDraw(open: $0) }
        if isWholeTurn || !hasSecond { endTurn() }
    }

    private mutating func endTurn() {
        table.endTurn()
    }

    /// Tira do monte, embaralhando as gastas quando ele acaba.
    private mutating func draw() -> Int? {
        if deck.isEmpty {
            deck = (0...Load.lead).flatMap { Array(repeating: $0, count: table.discard[$0]) }.shuffled(using: &random)
            table.discard = Load()
        }
        let card = deck.popLast()
        table.deckCount = deck.count
        return card
    }

    private mutating func refill() {
        // O laço tem limite: com poucas cartas em jogo, as madrinhas poderiam voltar para sempre.
        for attempt in 0..<4 {
            for slot in table.market.indices where table.market[slot] == nil { table.market[slot] = draw() }
            guard attempt < 3, table.market.count(where: { $0 == Load.lead }) >= TropeadaTable.crowdedLeads else { return }
            for slot in table.market.indices {
                if let card = table.market[slot] { table.discard[card] += 1 }
                table.market[slot] = nil
            }
        }
    }

    // MARK: Fim

    /// As contas de cada um. As encomendas só se conhecem no fim.
    public var scores: [Score]? {
        guard table.isOver else { return nil }
        return table.scores(hasTrailBonus: options.hasTrailBonus)
    }

    /// Mais pontos; no empate, mais encomendas cumpridas e depois a maior tropeada.
    public var winners: [Int]? {
        guard let scores else { return nil }
        let ranks = scores.map { [$0.total, $0.done.count, $0.longest] }
        let best = ranks.max { $0.lexicographicallyPrecedes($1) }!
        return ranks.indices.filter { ranks[$0] == best }
    }

    // MARK: Para testes

    var deckCards: [Int] { deck }
    var orderCards: [Int] { orderDeck }

    mutating func editForTest(_ edit: (inout TropeadaTable) -> Void) { edit(&table) }
}

extension TropeadaTable {
    /// Abre a trilha: cartas ao descarte, mulas no mapa, pontos na conta.
    mutating func pay(_ trail: Int, _ payment: Load) {
        let length = TropeadaMap.trails[trail].length
        players[turn].hand = players[turn].hand.map { $0 - payment }
        players[turn].handCount -= length
        // O que ele gastou pode ter sido o que pegou aberto.
        players[turn].shown = players[turn].shown - players[turn].shown.common(payment)
        players[turn].mules -= length
        players[turn].points += TropeadaMap.trailPoints[length]
        discard = discard + payment
        owners[trail] = turn
    }

    mutating func endTurn() {
        if let left = turnsLeft {
            turnsLeft = left - 1
        } else if players[turn].mules <= Self.fewMules {
            // Todos jogam mais uma vez, e quem começou o fim joga por último.
            turnsLeft = players.count
        }
        if turnsLeft == 0 || passes >= players.count {
            isOver = true
            return
        }
        turn = (turn + 1) % players.count
        phase = .turn
    }

    func scores(hasTrailBonus: Bool) -> [TropeadaState.Score] {
        let longest = players.indices.map { longestTrail(of: $0) }, best = longest.max()!
        return players.indices.map { seat in
            let orders = players[seat].orders ?? []
            return .init(
                trails: players[seat].points, done: orders.filter { isDone($0, by: seat) },
                missed: orders.filter { !isDone($0, by: seat) }, longest: longest[seat],
                bonus: hasTrailBonus && best > 0 && longest[seat] == best ? Self.trailBonus : 0)
        }
    }
}
