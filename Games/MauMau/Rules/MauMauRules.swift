import CardCore
import SuiteCore

public enum MauMauRules: MultiplayerRules {
    public typealias Options = MauMauOptions
    public typealias Observation = MauMauObservation

    public enum Move: Codable, Equatable, Sendable {
        /// `suit` é o naipe escolhido com um valete ou curinga; `announces`, o aviso de quem vai ficar com uma carta.
        case play(Card, suit: Suit? = nil, announces: Bool = false)
        /// Compra uma carta, ou toda a conta que chegou.
        case draw
        /// Fica com a carta comprada, ou passa porque não há o que comprar.
        case pass
        case nextRound
    }

    public enum Phase: String, Codable, Sendable { case play, over }

    /// O que aconteceu na última jogada. Todos na mesa viram.
    public enum Event: Codable, Equatable, Sendable {
        case played(seat: Int, card: Card, suit: Suit?)
        case drew(seat: Int, count: Int)
        case passed(seat: Int)
        case skipped(seat: Int)
        case reversed
        /// Ficou com uma carta sem avisar e comprou `count`.
        case forgot(seat: Int, count: Int)
    }

    /// Quem comprou por não ter o que jogar mostrou que não tinha nem este naipe nem este valor.
    public struct Lack: Codable, Equatable, Sendable {
        public let suit: Suit
        public let rank: Rank?
        /// Cartas que entraram na mão depois disso.
        public internal(set) var drawnSince = 0
    }

    public struct RoundResult: Codable, Equatable, Sendable {
        public let winner: Int
        /// O que cada um tinha na mão.
        public let costs: [Int]
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: MauMauOptions
        var random: SeededGenerator
        public internal(set) var hands: [[Card]] = []
        public internal(set) var stock: [Card] = []
        /// As cartas jogadas; a última é a de cima.
        public internal(set) var pile: [Card] = []
        /// O naipe a seguir: o da carta de cima ou o escolhido.
        public internal(set) var suit = Suit.clubs
        /// Quantas cartas quem está na vez tem de comprar.
        public internal(set) var pending = 0
        /// Quem está na vez já comprou uma, que é a última da mão.
        public internal(set) var hasDrawn = false
        public internal(set) var phase = Phase.play
        public internal(set) var turn = 0
        /// 1 no sentido do relógio, −1 no contrário.
        public internal(set) var direction = 1
        public internal(set) var events: [Event] = []
        public internal(set) var lacks: [Lack?] = []
        /// Zero para quem já saiu. Em uma rodada só, todos têm 1.
        public internal(set) var points: [Int]
        public internal(set) var roundNumber = 1
        public internal(set) var starter: Int
        public internal(set) var result: RoundResult?
        /// Em uma sala, os lugares de pessoas, em ordem. `nil` quando só o lugar 0 é de alguém.
        var people: [Int]?
        /// Em uma sala, o lugar da mesa em que está quem olha: os nomes do computador são os mesmos para todos.
        public internal(set) var viewer = 0

        init(options: MauMauOptions, random: SeededGenerator, starter: Int, points: [Int]) {
            self.options = options
            self.random = random
            self.starter = starter
            self.points = points
        }

        public var seatCount: Int { options.players }
        public func isAlive(_ seat: Int) -> Bool { points[seat] > 0 }
        public var aliveCount: Int { points.count { $0 > 0 } }

        /// A partida termina quando sobra um, ou quando o jogador sai: ninguém fica assistindo. Em uma sala ela segue
        /// enquanto alguma pessoa estiver jogando.
        public var isMatchOver: Bool {
            guard phase == .over else { return false }
            return options.length == .oneRound || aliveCount == 1 || !(people ?? [0]).contains(where: isAlive)
        }

        public var leaders: [Int] {
            if options.length == .oneRound, let result { return [result.winner] }
            return points.indices.filter { points[$0] == points.max()! }
        }

        public var top: Card { pile.last! }
        public var allCards: [Card] { hands.flatMap { $0 } + stock + pile }
        /// Quantas cartas ainda dá para comprar: o monte e, quando ele acaba, as jogadas menos a de cima.
        public var drawable: Int { stock.count + pile.count - 1 }

        func seat(after seat: Int, steps: Int = 1) -> Int {
            var (seat, steps) = (seat, steps)
            while steps != 0 {
                repeat { seat = (seat + direction * steps.signum() + seatCount) % seatCount } while !isAlive(seat)
                steps -= steps.signum()
            }
            return seat
        }

        /// Se a carta cai sobre a de cima, sem olhar de quem ela é.
        func matches(_ card: Card) -> Bool {
            if pending > 0 { return options.stacks && options.penalty(card) > 0 }
            return options.fits(card, on: top.rank, suit: suit)
        }
    }

    public static let rulesVersion = 2
    public static let defaultOptions = MauMauOptions()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var random = SeededGenerator(seed: seed)
        let starter = random.int(below: options.players)
        var state = State(options: options, random: random, starter: starter,
                          points: Array(repeating: options.length.points ?? 1, count: options.players))
        state.deal()
        return state
    }

    // MARK: O que se pode fazer

    /// As cartas que quem está na vez pode jogar.
    public static func playable(in state: State) -> [Card] {
        guard state.phase == .play else { return [] }
        let hand = state.hands[state.turn]
        // Depois de comprar uma, só ela pode sair.
        let candidates = state.hasDrawn && state.options.draw == .one ? Array(hand.suffix(1)) : hand
        if hand.count == 1, !state.options.canEnd(hand[0]) { return [] }
        return candidates.filter(state.matches)
    }

    public static func canDraw(in state: State) -> Bool {
        guard state.phase == .play else { return false }
        if state.pending > 0 { return true }
        guard state.drawable > 0 else { return false }
        if !state.hasDrawn { return true }
        return state.options.draw == .untilPlayable && playable(in: state).isEmpty
    }

    public static func canPass(in state: State) -> Bool {
        guard state.phase == .play, state.pending == 0 else { return false }
        if state.hasDrawn, state.options.draw == .one { return true }
        return !canDraw(in: state) && playable(in: state).isEmpty
    }

    /// Avisar só tem sentido ao jogar a penúltima carta.
    public static func canAnnounce(in state: State) -> Bool {
        state.phase == .play && state.options.announces && state.hands[state.turn].count == 2
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        switch move {
        case .play(let card, let suit, let announces):
            guard playable(in: state).contains(card), !announces || canAnnounce(in: state) else { return nil }
            // Na última carta não há naipe a escolher.
            guard card.choosesSuit ? suit != nil || state.hands[state.turn].count == 1 : suit == nil else { return nil }
            next.play(card, suit: suit, announces: announces)
        case .draw:
            guard canDraw(in: state) else { return nil }
            next.draw()
        case .pass:
            guard canPass(in: state) else { return nil }
            next.pass()
        case .nextRound:
            guard state.phase == .over, !state.isMatchOver else { return nil }
            next.roundNumber += 1
            next.direction = 1
            next.starter = next.seat(after: next.starter)
            next.deal()
        }
        return next
    }

    /// Todas as jogadas legais. As que esquecem o aviso também são.
    public static func legalMoves(in state: State) -> [Move] {
        if state.phase == .over { return state.isMatchOver ? [] : [.nextRound] }
        let announcing = canAnnounce(in: state) ? [true, false] : [false]
        return playable(in: state).flatMap { card in
            (card.choosesSuit ? Suit.allCases.map(Optional.some) : [nil]).flatMap { suit in
                announcing.map { Move.play(card, suit: suit, announces: $0) }
            }
        } + (canDraw(in: state) ? [.draw] : []) + (canPass(in: state) ? [.pass] : [])
    }

    public static func status(of state: State) -> GameStatus {
        state.isMatchOver ? .finished(.won(by: state.leaders.map { Seat($0) })) : .playing
    }

    /// Só dá para voltar atrás de uma carta jogada enquanto ninguém respondeu e nada novo apareceu.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        guard case .play = move, old.turn == 0, new.phase == .play else { return true }
        return new.hands[0].count != old.hands[0].count - 1
    }

    public static func seatToMove(in state: State) -> Seat? {
        if state.isMatchOver { return nil }
        // Entre uma rodada e outra, quem manda seguir é o jogador.
        return Seat(state.phase == .over ? 0 : state.turn)
    }
}

extension MauMauRules.State {
    mutating func deal() {
        // A primeira carta nunca tem efeito. No baralho curto pode não sobrar nenhuma assim: dá-se de novo.
        var first: Int?
        while first == nil {
            stock = random.shuffled(options.deck)
            hands = points.map { points in points > 0 ? (0..<options.handSize).map { _ in stock.removeLast() } : [] }
            first = stock.lastIndex { !options.isSpecial($0) }
        }
        pile = [stock.remove(at: first!)]
        suit = pile[0].suit!
        pending = 0
        hasDrawn = false
        direction = 1
        events = []
        lacks = points.map { _ in nil }
        result = nil
        turn = starter
        phase = .play
    }

    /// Dá até `count` cartas a um lugar e diz quantas havia.
    @discardableResult private mutating func give(_ count: Int, to seat: Int) -> Int {
        var given = 0
        while given < count {
            if stock.isEmpty {
                guard pile.count > 1 else { break }
                let top = pile.removeLast()
                stock = random.shuffled(pile)
                pile = [top]
            }
            hands[seat].append(stock.removeLast())
            given += 1
        }
        lacks[seat]?.drawnSince += given
        return given
    }

    private mutating func endTurn(steps: Int = 1) {
        turn = seat(after: turn, steps: steps)
        hasDrawn = false
    }

    mutating func play(_ card: Card, suit chosen: Suit?, announces: Bool) {
        let player = turn
        hands[player].remove(at: hands[player].lastIndex(of: card)!)
        pile.append(card)
        suit = card.choosesSuit ? chosen ?? card.suit ?? suit : card.suit!
        // Aproveita o vetor: as simulações passam por aqui milhares de vezes.
        events.removeAll(keepingCapacity: true)
        events.append(.played(seat: player, card: card, suit: card.choosesSuit && !hands[player].isEmpty ? suit : nil))

        if hands[player].count == 1, options.announces, !announces {
            events.append(.forgot(seat: player, count: give(2, to: player)))
        }
        if card.rank == .nine, options.nines {
            let previous = seat(after: player, steps: -1)
            events.append(.drew(seat: previous, count: give(1, to: previous)))
        }
        pending += options.penalty(card)
        var steps = 1
        if card.rank == .queen, options.queenReverses {
            direction = -direction
            events.append(.reversed)
            // Entre dois, inverter devolve a vez a quem jogou.
            if aliveCount == 2 { steps = 2 }
        }
        // Joga outra vez: serve o mesmo naipe ou outro ás, e sem nenhum compra.
        if card.rank == .ace, options.ace == .again { steps = 0 }
        if options.skips(card) {
            events.append(.skipped(seat: seat(after: player)))
            steps = 2
        }
        if hands[player].isEmpty { return finish(winner: player) }
        endTurn(steps: steps)
    }

    mutating func draw() {
        let player = turn
        if pending > 0 {
            events = [.drew(seat: player, count: give(pending, to: player))]
            pending = 0
            return endTurn()
        }
        if !hasDrawn { lacks[player] = .init(suit: suit, rank: top.rank) }
        events = [.drew(seat: player, count: give(1, to: player))]
        hasDrawn = true
        if MauMauRules.playable(in: self).isEmpty, options.draw == .one || drawable == 0 {
            // A carta nova também não servia.
            lacks[player]?.drawnSince = 0
            endTurn()
        }
    }

    mutating func pass() {
        events = [.passed(seat: turn)]
        endTurn()
    }

    /// A conta da última carta ainda cai em quem vem depois.
    private mutating func finish(winner: Int) {
        if pending > 0 {
            let victim = seat(after: winner)
            events.append(.drew(seat: victim, count: give(pending, to: victim)))
            pending = 0
        }
        phase = .over
        hasDrawn = false
        let costs = hands.map { $0.reduce(0) { $0 + $1.cost } }
        result = .init(winner: winner, costs: costs)
        guard options.length != .oneRound else { return }
        for seat in points.indices { points[seat] = max(0, points[seat] - costs[seat]) }
    }
}

/// O que um lugar sabe: a própria mão, as cartas jogadas e o que cada um mostrou não ter.
public struct MauMauObservation: Equatable, Sendable {
    public let seat: Int
    public let options: MauMauOptions
    public let phase: MauMauRules.Phase
    public let turn: Int
    public let direction: Int
    public let hand: [Card]
    public let handCounts: [Int]
    public let pile: [Card]
    public let suit: Suit
    public let pending: Int
    public let hasDrawn: Bool
    public let lacks: [MauMauRules.Lack?]
    public let points: [Int]
}

extension MauMauRules {
    public static func observation(of state: State, for seat: Seat) -> MauMauObservation {
        MauMauObservation(
            seat: seat.index, options: state.options, phase: state.phase, turn: state.turn, direction: state.direction,
            hand: state.hands[seat.index], handCounts: state.hands.map(\.count), pile: state.pile, suit: state.suit,
            pending: state.pending, hasDrawn: state.hasDrawn, lacks: state.lacks, points: state.points)
    }
}
