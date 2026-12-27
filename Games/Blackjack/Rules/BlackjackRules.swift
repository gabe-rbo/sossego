import CardCore
import SuiteCore

public enum BlackjackRules: MultiplayerRules {
    public typealias Options = BlackjackOptions
    public typealias Observation = BlackjackObservation

    public enum Move: Codable, Equatable, Sendable {
        case bet(Int)
        /// Responder se quer o seguro contra o blackjack da banca.
        case insure(Bool)
        case hit, stand, double, split, surrender
        case nextRound
    }

    public enum Phase: String, Codable, Sendable { case bet, insurance, play, over }

    public enum Outcome: String, Codable, Sendable { case blackjack, win, push, loss, bust, surrender }

    public struct Hand: Codable, Equatable, Sendable {
        public internal(set) var cards: [Card]
        public internal(set) var bet: Int
        public internal(set) var isDoubled = false
        /// Veio de um par dividido: um ás com dez é só 21.
        public internal(set) var isSplit = false
        public internal(set) var isDone = false
        public internal(set) var outcome: Outcome?

        public var value: HandValue { HandValue(cards) }
        public var isNatural: Bool { !isSplit && cards.isNatural }
    }

    public struct Player: Codable, Equatable, Sendable {
        /// As fichas fora da mesa.
        public internal(set) var chips: Int
        public internal(set) var hands: [Hand] = []
        /// O que apostou nesta rodada, antes de dobrar ou dividir. `nil` até apostar.
        public internal(set) var bet: Int?
        public internal(set) var insurance = 0
        /// Quanto a rodada rendeu, já no fim dela.
        public internal(set) var net = 0

        /// O que ele tem na mesa durante a rodada, somando dobras, pares divididos e o seguro.
        public var stake: Int { hands.reduce(insurance) { $0 + $1.bet } }
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: BlackjackOptions
        var random: SeededGenerator
        /// O sapato: as cartas por sair, a próxima no fim.
        public internal(set) var shoe: [Card]
        /// Cartas de rodadas passadas desde que se embaralhou. Todos as viram.
        public internal(set) var discards: [Card] = []
        public internal(set) var dealer: [Card] = []
        /// A segunda carta da banca está fechada.
        public internal(set) var isHoleHidden = false
        /// A banca olhou a carta fechada e disse que não tem blackjack.
        public internal(set) var hasPeeked = false
        public internal(set) var players: [Player]
        public internal(set) var phase = Phase.bet
        public internal(set) var turn = 0
        /// Qual das mãos de quem está na vez.
        public internal(set) var handIndex = 0
        public internal(set) var roundNumber = 1
        /// Quem aposta e joga primeiro; muda a cada rodada.
        public internal(set) var first: Int
        /// Embaralhou-se antes desta rodada.
        public internal(set) var isFreshShoe = true
        /// Em uma sala, os lugares de pessoas, em ordem. `nil` quando só o lugar 0 é de alguém.
        var people: [Int]?
        /// Em uma sala, o lugar da mesa em que está quem olha: os nomes do computador são os mesmos para todos.
        public internal(set) var viewer = 0

        public var seatCount: Int { options.players }

        /// Ainda está na partida: jogou esta rodada ou tem com que apostar na próxima.
        public func isAlive(_ seat: Int) -> Bool {
            players[seat].bet != nil && phase != .over || players[seat].chips >= BlackjackOptions.minBet
        }

        /// A partida acaba depois da última rodada, quando sobra um, ou quando o jogador fica sem fichas. Em uma sala ela
        /// segue enquanto alguma pessoa estiver jogando.
        public var isMatchOver: Bool {
            guard phase == .over else { return false }
            let alive = players.indices.filter(isAlive)
            return roundNumber >= options.rounds || alive.count < min(2, seatCount)
                || !(people ?? [0]).contains(where: isAlive)
        }

        /// Tudo o que é de um lugar, na mão ou na mesa. Depois do acerto, as apostas já foram pagas ou perdidas.
        public func total(_ seat: Int) -> Int { players[seat].chips + (phase == .over ? 0 : players[seat].stake) }

        public var leaders: [Int] {
            let totals = players.indices.map(total), best = totals.max()!
            return totals.indices.filter { totals[$0] == best }
        }

        /// Os lugares na ordem desta rodada.
        var order: [Int] { (0..<seatCount).map { (first + $0) % seatCount } }

        /// As cartas da banca que todos veem.
        public var shownDealer: [Card] { isHoleHidden ? Array(dealer.prefix(1)) : dealer }
        public var allCards: [Card] { shoe + discards + dealer + players.flatMap { $0.hands.flatMap(\.cards) } }
        public var hand: Hand? {
            phase == .play && players[turn].hands.indices.contains(handIndex) ? players[turn].hands[handIndex] : nil
        }
    }

    public static let rulesVersion = 1
    public static let defaultOptions = BlackjackOptions()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var random = SeededGenerator(seed: seed)
        let first = random.int(below: options.players)
        let shoe = random.shuffled([Card].decks(options.decks))
        var state = State(options: options, random: random, shoe: shoe,
                          players: (0..<options.players).map { _ in Player(chips: BlackjackOptions.startingChips) }, first: first)
        state.turn = first
        return state
    }

    // MARK: O que se pode fazer

    /// A maior aposta de quem está na vez, em múltiplos de 10.
    public static func maxBet(in state: State) -> Int {
        min(BlackjackOptions.maxBet, state.players[state.turn].chips / 10 * 10)
    }

    public static func canDouble(in state: State) -> Bool {
        guard let hand = state.hand, hand.cards.count == 2, state.players[state.turn].chips >= hand.bet else { return false }
        return (!hand.isSplit || state.options.doublesAfterSplit) && state.options.doubling.allows(hand.value)
    }

    public static func canSplit(in state: State) -> Bool {
        guard let hand = state.hand, hand.cards.count == 2, state.players[state.turn].chips >= hand.bet else { return false }
        return hand.cards[0].points == hand.cards[1].points && state.players[state.turn].hands.count < state.options.maxHands
    }

    public static func canSurrender(in state: State) -> Bool {
        guard let hand = state.hand else { return false }
        return state.options.surrenders && hand.cards.count == 2 && !hand.isSplit
    }

    /// O seguro custa metade da aposta.
    public static func canInsure(in state: State) -> Bool {
        state.phase == .insurance && state.players[state.turn].chips >= state.players[state.turn].bet! / 2
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        switch (move, state.phase) {
        case (.bet(let amount), .bet):
            guard amount % 10 == 0, (BlackjackOptions.minBet...maxBet(in: state)).contains(amount) else { return nil }
            next.bet(amount)
        case (.insure(let wants), .insurance):
            guard !wants || canInsure(in: state) else { return nil }
            next.insure(wants)
        case (.hit, .play): next.hit()
        case (.stand, .play): next.stand()
        case (.double, .play):
            guard canDouble(in: state) else { return nil }
            next.double()
        case (.split, .play):
            guard canSplit(in: state) else { return nil }
            next.split()
        case (.surrender, .play):
            guard canSurrender(in: state) else { return nil }
            next.surrender()
        case (.nextRound, .over):
            guard !state.isMatchOver else { return nil }
            next.startRound()
        default: return nil
        }
        return next
    }

    /// Todas as jogadas legais.
    public static func legalMoves(in state: State) -> [Move] {
        switch state.phase {
        case .bet: stride(from: BlackjackOptions.minBet, through: maxBet(in: state), by: 10).map(Move.bet)
        case .insurance: canInsure(in: state) ? [.insure(false), .insure(true)] : [.insure(false)]
        case .play:
            [.stand, .hit] + (canDouble(in: state) ? [.double] : []) + (canSplit(in: state) ? [.split] : [])
                + (canSurrender(in: state) ? [.surrender] : [])
        case .over: state.isMatchOver ? [] : [.nextRound]
        }
    }

    public static func status(of state: State) -> GameStatus {
        guard state.isMatchOver else { return .playing }
        guard state.seatCount == 1 else { return .finished(.won(by: state.leaders.map { Seat($0) })) }
        let total = state.total(0), start = BlackjackOptions.startingChips
        return .finished(total > start ? .won(by: [Seat(0)]) : total == start ? .draw : .lost)
    }

    /// Só dá para voltar atrás de uma aposta ou de uma parada enquanto ninguém respondeu e nenhuma carta saiu.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        guard old.turn == 0 else { return true }
        return switch move {
        case .bet: new.phase != .bet
        case .stand: new.phase != .play || new.allShown != old.allShown
        default: true
        }
    }

    public static func seatToMove(in state: State) -> Seat? {
        if state.isMatchOver { return nil }
        // Entre uma rodada e outra, quem manda seguir é o jogador.
        return Seat(state.phase == .over ? 0 : state.turn)
    }
}

extension BlackjackRules.State {
    /// Quantas cartas já saíram do sapato.
    fileprivate var allShown: Int { discards.count + dealer.count + players.reduce(0) { $0 + $1.hands.reduce(0) { $0 + $1.cards.count } } }

    mutating func take() -> Card {
        if shoe.isEmpty {
            shoe = random.shuffled(discards)
            discards = []
        }
        return shoe.removeLast()
    }

    fileprivate func next(after seat: Int, where isWaiting: (Int) -> Bool) -> Int? {
        let order = order
        return order[(order.firstIndex(of: seat)! + 1)...].first(where: isWaiting)
    }

    mutating func bet(_ amount: Int) {
        players[turn].bet = amount
        if let next = next(after: turn, where: { players[$0].chips >= BlackjackOptions.minBet }) { turn = next } else { deal() }
    }

    private mutating func deal() {
        let seats = order.filter { players[$0].bet != nil }
        for seat in seats {
            players[seat].chips -= players[seat].bet!
            players[seat].hands = [.init(cards: [], bet: players[seat].bet!)]
        }
        for round in 0..<2 {
            for seat in seats { players[seat].hands[0].cards.append(take()) }
            if round == 0 || options.holeCard { dealer.append(take()) }
        }
        isHoleHidden = options.holeCard
        turn = seats[0]
        if options.insures, dealer[0].points == 1 { phase = .insurance } else { peek() }
    }

    mutating func insure(_ wants: Bool) {
        if wants {
            players[turn].insurance = players[turn].bet! / 2
            players[turn].chips -= players[turn].insurance
        }
        if let next = next(after: turn, where: { !players[$0].hands.isEmpty }) { turn = next } else { peek() }
    }

    /// A banca olha a carta fechada; se tem blackjack, a rodada acaba ali.
    private mutating func peek() {
        phase = .play
        if options.holeCard, dealer[0].points == 1 || dealer[0].points == 10 {
            if dealer.isNatural { return settle() }
            hasPeeked = true
        }
        turn = order.first { !players[$0].hands.isEmpty }!
        handIndex = 0
        for seat in players.indices where players[seat].hands.first?.isNatural == true { players[seat].hands[0].isDone = true }
        advance()
    }

    /// Passa por quem não tem mais o que decidir.
    private mutating func advance() {
        while true {
            while handIndex < players[turn].hands.count {
                // A segunda metade de um par recebe a carta que falta quando chega a vez dela.
                if players[turn].hands[handIndex].cards.count == 1 { players[turn].hands[handIndex].cards.append(take()) }
                if players[turn].hands[handIndex].value.total >= 21 { players[turn].hands[handIndex].isDone = true }
                if !players[turn].hands[handIndex].isDone { return }
                handIndex += 1
            }
            guard let next = next(after: turn, where: { !players[$0].hands.isEmpty }) else { return playDealer() }
            (turn, handIndex) = (next, 0)
        }
    }

    mutating func hit() {
        players[turn].hands[handIndex].cards.append(take())
        advance()
    }

    mutating func stand() {
        players[turn].hands[handIndex].isDone = true
        advance()
    }

    mutating func double() {
        let bet = players[turn].hands[handIndex].bet
        players[turn].chips -= bet
        players[turn].hands[handIndex].bet += bet
        players[turn].hands[handIndex].isDoubled = true
        players[turn].hands[handIndex].cards.append(take())
        players[turn].hands[handIndex].isDone = true
        advance()
    }

    mutating func split() {
        var hand = players[turn].hands[handIndex]
        let isAces = hand.cards[0].points == 1
        players[turn].chips -= hand.bet
        hand.isSplit = true
        var other = hand
        (hand.cards, other.cards) = ([hand.cards[0]], [hand.cards[1]])
        if isAces {
            // Ases divididos recebem uma carta cada um, e só.
            hand.cards.append(take())
            other.cards.append(take())
            (hand.isDone, other.isDone) = (true, true)
        }
        players[turn].hands[handIndex] = hand
        players[turn].hands.insert(other, at: handIndex + 1)
        advance()
    }

    mutating func surrender() {
        players[turn].hands[handIndex].outcome = .surrender
        players[turn].hands[handIndex].isDone = true
        advance()
    }

    private mutating func playDealer() {
        isHoleHidden = false
        let isNeeded = players.contains { $0.hands.contains { !$0.value.isBust && !$0.isNatural && $0.outcome == nil } }
        // Sem carta fechada, a segunda sai agora mesmo que só reste conferir um blackjack ou pagar um seguro.
        let isChecking = !options.holeCard && players.contains { player in
            player.insurance > 0 || player.hands.contains(where: \.isNatural)
        }
        if dealer.count == 1, isNeeded || isChecking { dealer.append(take()) }
        while isNeeded, mustHit(HandValue(dealer)) { dealer.append(take()) }
        settle()
    }

    private func mustHit(_ value: HandValue) -> Bool {
        value.total < 17 || value.total == 17 && value.isSoft && options.hitsSoft17
    }

    private mutating func settle() {
        phase = .over
        isHoleHidden = false
        let bank = HandValue(dealer).total, hasNatural = dealer.isNatural
        for seat in players.indices where !players[seat].hands.isEmpty {
            var back = 0
            for index in players[seat].hands.indices {
                let hand = players[seat].hands[index]
                let outcome: BlackjackRules.Outcome = if hand.outcome == .surrender { hasNatural ? .loss : .surrender }
                    else if hand.value.isBust { .bust }
                    else if hand.isNatural { hasNatural ? .push : .blackjack }
                    else if hasNatural { .loss }
                    else if bank > 21 || hand.value.total > bank { .win }
                    else { hand.value.total == bank ? .push : .loss }
                players[seat].hands[index].outcome = outcome
                switch outcome {
                case .blackjack: back += hand.bet + options.payout.prize(hand.bet)
                case .win: back += 2 * hand.bet
                case .push: back += hand.bet
                case .surrender: back += hand.bet / 2
                case .loss, .bust: break
                }
            }
            if hasNatural { back += 3 * players[seat].insurance }
            players[seat].net = back - players[seat].stake
            players[seat].chips += back
        }
    }

    fileprivate mutating func startRound() {
        discards += dealer + players.flatMap { $0.hands.flatMap(\.cards) }
        dealer = []
        (isHoleHidden, hasPeeked) = (false, false)
        for seat in players.indices {
            players[seat].hands = []
            (players[seat].bet, players[seat].insurance, players[seat].net) = (nil, 0, 0)
        }
        // Embaralha quando resta um quarto do sapato.
        isFreshShoe = shoe.count < options.decks * 13
        if isFreshShoe {
            shoe = random.shuffled(shoe + discards)
            discards = []
        }
        roundNumber += 1
        phase = .bet
        repeat { first = (first + 1) % seatCount } while players[first].chips < BlackjackOptions.minBet
        (turn, handIndex) = (first, 0)
    }
}

/// O que um lugar sabe. Neste jogo tudo é público, menos a carta fechada da banca e a ordem do sapato.
public struct BlackjackObservation: Equatable, Sendable {
    public let seat: Int
    public let options: BlackjackOptions
    public let phase: BlackjackRules.Phase
    public let turn: Int
    public let handIndex: Int
    public let first: Int
    public let roundNumber: Int
    public let dealer: [Card]
    public let isHoleHidden: Bool
    public let hasPeeked: Bool
    public let players: [BlackjackRules.Player]
    public let discards: [Card]
    public let canDouble: Bool
    public let canSplit: Bool
    public let canSurrender: Bool
    public let canInsure: Bool
    public let maxBet: Int
}

extension BlackjackRules {
    public static func observation(of state: State, for seat: Seat) -> BlackjackObservation {
        BlackjackObservation(
            seat: seat.index, options: state.options, phase: state.phase, turn: state.turn, handIndex: state.handIndex,
            first: state.first, roundNumber: state.roundNumber, dealer: state.shownDealer, isHoleHidden: state.isHoleHidden,
            hasPeeked: state.hasPeeked, players: state.players, discards: state.discards, canDouble: canDouble(in: state),
            canSplit: canSplit(in: state), canSurrender: canSurrender(in: state), canInsure: canInsure(in: state),
            maxBet: maxBet(in: state))
    }
}
