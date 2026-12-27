import CardCore
import SuiteCore

/// Texas hold'em de eliminação, com fichas de brincadeira.
public enum PoquerRules: MultiplayerRules {
    public typealias Options = PoquerOptions
    public typealias Observation = PoquerObservation

    public enum Move: Codable, Equatable, Sendable {
        case fold, check, call
        /// Apostar ou aumentar: quanto ficará à frente de quem joga nesta rodada de apostas.
        case raise(to: Int)
        case nextHand
    }

    public enum Street: Int, Codable, Sendable, CaseIterable { case preflop, flop, turn, river }

    public enum Action: String, Codable, Sendable { case small, big, fold, check, call, bet, raise }

    /// O que alguém fez nesta mão, à vista de todos.
    public struct Event: Codable, Equatable, Sendable {
        public internal(set) var seat: Int
        public let street: Street
        public let action: Action
        /// O pote antes, o que custava pagar e quanto a pessoa pôs.
        public let pot: Int
        public let cost: Int
        public let paid: Int
        /// Quantas vezes já se tinha apostado ou aumentado nesta rodada de apostas, sem contar os blinds.
        public let raises: Int
    }

    /// Como alguém vem jogando na partida. Qualquer um na mesa poderia ter anotado.
    public struct Habits: Codable, Equatable, Sendable {
        public internal(set) var hands = 0
        /// Mãos em que pôs fichas por vontade própria antes do flop, e em que aumentou.
        public internal(set) var entered = 0
        public internal(set) var raised = 0
        /// Vezes em que podia apostar primeiro depois do flop, e em que apostou.
        public internal(set) var decisions = 0
        public internal(set) var bets = 0
        /// Vezes em que teve de pagar para seguir depois do flop, e em que desistiu.
        public internal(set) var faced = 0
        public internal(set) var folds = 0
    }

    public struct Player: Codable, Equatable, Sendable {
        public internal(set) var chips: Int
        public internal(set) var cards: [Card] = []
        /// Nesta rodada de apostas, e na mão inteira.
        public internal(set) var bet = 0
        public internal(set) var paid = 0
        public internal(set) var hasFolded = false
        public internal(set) var hasActed = false
        public internal(set) var isShown = false
        /// A última ação nesta rodada de apostas; quem desistiu continua com `fold`.
        public internal(set) var action: Action?
        /// O que recebeu do pote no fim da mão.
        public internal(set) var won = 0
        public internal(set) var habits = Habits()

        /// Está na mão, com cartas.
        public var isIn: Bool { !cards.isEmpty && !hasFolded }
        public var isAllIn: Bool { isIn && chips == 0 }
        var canAct: Bool { isIn && chips > 0 }
    }

    /// Um pote e quem ficou com ele.
    public struct Award: Codable, Equatable, Sendable {
        public let amount: Int
        public internal(set) var winners: [Int]
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: PoquerOptions
        var random: SeededGenerator
        /// As cartas por sair, a próxima no fim.
        var deck: [Card] = []
        public internal(set) var board: [Card] = []
        public internal(set) var players: [Player]
        public internal(set) var street = Street.preflop
        /// A mão acabou e as fichas já foram entregues.
        public internal(set) var isOver = false
        public internal(set) var button: Int
        public internal(set) var turn = 0
        public internal(set) var handNumber = 1
        /// A maior aposta desta rodada, e de quanto foi o último aumento inteiro.
        public internal(set) var bet = 0
        public internal(set) var lastRaise = 0
        public internal(set) var raises = 0
        public internal(set) var events: [Event] = []
        public internal(set) var awards: [Award] = []
        /// Em uma sala, os lugares de pessoas, em ordem. `nil` quando só o lugar 0 é de alguém.
        var people: [Int]?
        /// Em uma sala, o lugar da mesa em que está quem olha: os nomes do computador são os mesmos para todos.
        public internal(set) var viewer = 0

        public var seatCount: Int { options.players }
        public var bigBlind: Int { options.bigBlind(hand: handNumber) }
        public var ante: Int { options.ante(hand: handNumber) }
        /// Tudo o que já se pôs nesta mão.
        public var pot: Int { isOver ? 0 : players.reduce(0) { $0 + $1.paid } }
        /// Quanto custa a quem está na vez seguir na mão.
        public var cost: Int { min(players[turn].chips, bet - players[turn].bet) }

        /// Ainda está na partida.
        public func isAlive(_ seat: Int) -> Bool { players[seat].chips > 0 || !isOver && players[seat].isIn }

        /// Quem fica sem fichas sai. A partida acaba quando sobra um ou quando o jogador sai; em uma sala ela segue
        /// enquanto alguma pessoa estiver jogando.
        public var isMatchOver: Bool {
            isOver && (players.count { $0.chips > 0 } < 2 || !(people ?? [0]).contains(where: isAlive))
        }

        public var leaders: [Int] {
            let best = players.map(\.chips).max()!
            return players.indices.filter { players[$0].chips == best }
        }

        /// Os lugares depois de `seat`, até voltar a ele.
        func seats(after seat: Int) -> [Int] { (1...seatCount).map { (seat + $0) % seatCount } }

        /// A melhor combinação de um lugar com a mesa.
        public func rank(_ seat: Int) -> HandRank? {
            board.count >= 3 && !players[seat].cards.isEmpty ? HandRank(players[seat].cards + board) : nil
        }
    }

    public static let rulesVersion = 1
    public static let defaultOptions = PoquerOptions()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var random = SeededGenerator(seed: seed)
        let button = random.int(below: options.players)
        var state = State(options: options, random: random,
                          players: (0..<options.players).map { _ in Player(chips: options.stack) }, button: button)
        state.startHand()
        return state
    }

    // MARK: O que se pode fazer

    /// Para quanto quem está na vez pode levar a aposta. `nil` se não pode aumentar. Os valores são múltiplos da menor ficha.
    public static func raiseRange(in state: State) -> ClosedRange<Int>? {
        let player = state.players[state.turn], cost = state.bet - player.bet
        guard !state.isOver, player.chips > cost,
              // Quem já jogou só aumenta de novo se o que falta pagar chega a um aumento inteiro.
              !player.hasActed || cost >= state.lastRaise,
              // Não há por que aumentar se ninguém mais tem fichas para pagar.
              state.players.indices.contains(where: { $0 != state.turn && state.players[$0].canAct }) else { return nil }
        let all = player.bet + player.chips
        switch state.options.limit {
        case .none: return min(all, state.bet + state.lastRaise)...all
        case .pot:
            let low = state.bet + state.lastRaise
            return min(all, low)...min(all, max(low, state.bet + state.pot + cost))
        case .fixed:
            // Uma aposta e três aumentos; entre dois, sem teto.
            let blind = state.street == .preflop ? 1 : 0
            guard state.raises + blind < 4 || state.players.count(where: \.isIn) == 2 else { return nil }
            let amount = min(all, state.bet + state.fixedBet)
            return amount...amount
        }
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        if state.isOver {
            guard move == .nextHand, !state.isMatchOver else { return nil }
            next.handNumber += 1
            next.button = state.seats(after: state.button).first { state.players[$0].chips > 0 }!
            next.startHand()
            return next
        }
        switch move {
        case .fold where state.cost > 0: next.act(.fold, paying: 0)
        case .check where state.cost == 0: next.act(.check, paying: 0)
        case .call where state.cost > 0: next.act(.call, paying: state.cost)
        case .raise(let amount):
            guard let range = raiseRange(in: state), range.contains(amount), amount % PoquerOptions.chip == 0 else { return nil }
            next.act(state.bet == 0 ? .bet : .raise, paying: amount - state.players[state.turn].bet)
        default: return nil
        }
        return next
    }

    /// Todas as jogadas legais.
    public static func legalMoves(in state: State) -> [Move] {
        if state.isOver { return state.isMatchOver ? [] : [.nextHand] }
        let raises = raiseRange(in: state).map { stride(from: $0.lowerBound, through: $0.upperBound, by: PoquerOptions.chip) }
        return (state.cost > 0 ? [.fold, .call] : [.check]) + (raises?.map { .raise(to: $0) } ?? [])
    }

    public static func status(of state: State) -> GameStatus {
        state.isMatchOver ? .finished(.won(by: state.leaders.map { Seat($0) })) : .playing
    }

    /// Só dá para voltar atrás enquanto ninguém respondeu e nenhuma carta saiu.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        old.turn != 0 || old.isOver || new.isOver || new.street != old.street
    }

    public static func seatToMove(in state: State) -> Seat? {
        if state.isMatchOver { return nil }
        // Entre uma mão e outra, quem manda seguir é o jogador.
        return Seat(state.isOver ? 0 : state.turn)
    }
}

extension PoquerRules.State {
    /// A aposta do limite fixo: um big blind nas duas primeiras rodadas, dois nas outras.
    var fixedBet: Int { bigBlind * (street.rawValue < 2 ? 1 : 2) }

    fileprivate mutating func startHand() {
        deck = random.shuffled([Card].decks(1))
        (board, events, awards) = ([], [], [])
        (street, isOver) = (.preflop, false)
        let seats = seats(after: button).filter { players[$0].chips > 0 }
        for seat in players.indices {
            let old = players[seat]
            players[seat] = .init(chips: old.chips)
            players[seat].habits = old.habits
        }
        for _ in 0..<2 { for seat in seats { players[seat].cards.append(deck.removeLast()) } }
        for seat in seats {
            players[seat].habits.hands += 1
            pay(ante, from: seat, isBet: false)
        }
        // Entre dois, quem tem o botão põe o small blind e fala primeiro antes do flop.
        let small = seats.count == 2 ? button : seats[0], big = seats.count == 2 ? seats[0] : seats[1]
        post(.small, bigBlind / 2, by: small)
        post(.big, bigBlind, by: big)
        (bet, lastRaise, raises) = (bigBlind, bigBlind, 0)
        advance(after: big)
    }

    private mutating func pay(_ amount: Int, from seat: Int, isBet: Bool = true) {
        let amount = min(amount, players[seat].chips)
        players[seat].chips -= amount
        players[seat].paid += amount
        if isBet { players[seat].bet += amount }
    }

    private mutating func post(_ action: PoquerRules.Action, _ amount: Int, by seat: Int) {
        pay(amount, from: seat)
        players[seat].action = action
    }

    fileprivate mutating func act(_ action: PoquerRules.Action, paying amount: Int) {
        let seat = turn
        note(action)
        events.append(.init(seat: seat, street: street, action: action, pot: pot, cost: cost, paid: amount, raises: raises))
        pay(amount, from: seat)
        players[seat].action = action
        players[seat].hasActed = true
        if action == .fold { players[seat].hasFolded = true }
        if players[seat].bet > bet {
            let raise = players[seat].bet - bet, isWhole = raise >= (options.limit == .fixed ? fixedBet : lastRaise)
            // Um all-in menor que um aumento inteiro sobe o preço, mas não o tamanho do próximo aumento.
            if isWhole { lastRaise = raise }
            if isWhole || bet == 0 { raises += 1 }
            bet = players[seat].bet
        }
        advance(after: seat)
    }

    private mutating func note(_ action: PoquerRules.Action) {
        let isFirst = !events.contains { $0.seat == turn && $0.street == .preflop && $0.action != .fold && $0.action != .check }
        let isRaise = action == .bet || action == .raise
        let hasRaised = events.contains { $0.seat == turn && $0.street == .preflop && $0.action == .raise }
        if street == .preflop {
            if isFirst, isRaise || action == .call { players[turn].habits.entered += 1 }
            if isRaise, !hasRaised { players[turn].habits.raised += 1 }
        } else if cost == 0 {
            players[turn].habits.decisions += 1
            if isRaise { players[turn].habits.bets += 1 }
        }
        if street != .preflop, cost > 0 {
            players[turn].habits.faced += 1
            if action == .fold { players[turn].habits.folds += 1 }
        }
    }

    /// Passa a vez, vira cartas ou encerra a mão.
    private mutating func advance(after seat: Int) {
        if players.count(where: \.isIn) == 1 { return finish() }
        let waiting = seats(after: seat).filter { players[$0].canAct && (!players[$0].hasActed || players[$0].bet < bet) }
        // Quem é o único com fichas e já cobriu os outros não tem o que decidir.
        let isAlone = players.count(where: \.canAct) == 1
        if let next = waiting.first, !isAlone || players[next].bet < players.indices.filter({ $0 != next }).map({ players[$0].bet }).max()! {
            turn = next
            return
        }
        if street == .river { return finish() }
        for seat in players.indices {
            (players[seat].bet, players[seat].hasActed) = (0, false)
            if !players[seat].hasFolded { players[seat].action = nil }
        }
        street = .init(rawValue: street.rawValue + 1)!
        (bet, lastRaise, raises) = (0, options.limit == .fixed ? fixedBet : bigBlind, 0)
        for _ in 0..<(street == .flop ? 3 : 1) { board.append(deck.removeLast()) }
        advance(after: button)
    }

    private mutating func finish() {
        // O que ninguém pagou volta para quem apostou.
        let paid = players.map(\.paid).sorted(by: >), extra = paid[0] - paid[1]
        if extra > 0 {
            let top = players.firstIndex { $0.paid == paid[0] }!
            players[top].paid -= extra
            players[top].chips += extra
        }
        let rivals = players.indices.filter { players[$0].isIn }
        if rivals.count > 1 { for seat in rivals { players[seat].isShown = true } }
        for pot in pots {
            let ranks = pot.seats.map { rivals.count > 1 ? HandRank(players[$0].cards + board).score : 0 }, best = ranks.max()!
            let winners = zip(pot.seats, ranks).filter { $0.1 == best }.map(\.0), chip = PoquerOptions.chip
            // A sobra de uma divisão vai de ficha em ficha, começando à esquerda do botão.
            let share = pot.amount / chip / winners.count * chip
            var rest = pot.amount - share * winners.count
            for seat in seats(after: button) where winners.contains(seat) {
                players[seat].won += share + min(chip, rest)
                rest -= min(chip, rest)
            }
            awards.append(.init(amount: pot.amount, winners: winners))
        }
        for seat in players.indices { players[seat].chips += players[seat].won }
        isOver = true
    }

    /// O pote principal e os paralelos: quem entrou com menos só disputa até onde pagou.
    public var pots: [(amount: Int, seats: [Int])] {
        let rivals = players.indices.filter { players[$0].isIn }
        var result: [(amount: Int, seats: [Int])] = [], below = 0
        let levels = Set(rivals.map { players[$0].paid }).sorted()
        for level in levels {
            // O que alguém que desistiu pôs a mais fica no último.
            let top = level == levels.last ? Int.max : level
            let amount = players.reduce(0) { $0 + max(0, min($1.paid, top) - below) }
            let seats = rivals.filter { players[$0].paid >= level }
            if amount > 0 { result.append((amount, seats)) }
            below = level
        }
        return result
    }
}

/// O que um lugar sabe: as próprias cartas, a mesa, as fichas e tudo o que se fez à vista de todos.
public struct PoquerObservation: Equatable, Sendable {
    public let seat: Int
    public let options: PoquerOptions
    /// As cartas dos outros só aparecem se foram mostradas.
    public let players: [PoquerRules.Player]
    /// Quantas cartas cada um tem.
    public let isDealt: [Bool]
    public let board: [Card]
    public let street: PoquerRules.Street
    public let isOver: Bool
    public let button: Int
    public let turn: Int
    public let handNumber: Int
    public let bigBlind: Int
    public let pot: Int
    public let bet: Int
    public let cost: Int
    public let raises: Int
    public let raiseRange: ClosedRange<Int>?
    public let events: [PoquerRules.Event]
}

extension PoquerRules {
    public static func observation(of state: State, for seat: Seat) -> PoquerObservation {
        var players = state.players
        for other in players.indices where other != seat.index && !players[other].isShown { players[other].cards = [] }
        return PoquerObservation(
            seat: seat.index, options: state.options, players: players, isDealt: state.players.map { !$0.cards.isEmpty },
            board: state.board, street: state.street, isOver: state.isOver, button: state.button, turn: state.turn,
            handNumber: state.handNumber, bigBlind: state.bigBlind, pot: state.pot, bet: state.bet, cost: state.cost,
            raises: state.raises, raiseRange: raiseRange(in: state), events: state.events)
    }
}
