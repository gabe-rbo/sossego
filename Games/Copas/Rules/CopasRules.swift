import CardCore
import SuiteCore

public enum CopasRules: MultiplayerRules {
    public typealias Options = CopasOptions
    public typealias Observation = CopasObservation

    public enum Move: Codable, Equatable, Sendable {
        /// As três cartas que o lugar passa adiante.
        case pass([Card])
        case play(Card)
        case nextHand
    }

    public enum Phase: String, Codable, Sendable { case pass, play, over }

    public struct Play: Codable, Equatable, Sendable {
        public let seat: Int
        public let card: Card
    }

    public struct Trick: Codable, Equatable, Sendable {
        public let leader: Int
        public internal(set) var plays: [Play] = []

        public var isComplete: Bool { plays.count == CopasRules.seatCount }
        /// Quem está ganhando: a mais alta do naipe que abriu.
        public var winner: Int? {
            guard let suit = plays.first?.card.suit else { return nil }
            return plays.filter { $0.card.suit == suit }.max { $0.card.power < $1.card.power }!.seat
        }
    }

    /// Pontos de cada lugar em uma rodada, já com a lua aplicada.
    public struct HandResult: Codable, Equatable, Sendable {
        public let points: [Int]
        /// Quem levou todas as copas e a dama.
        public let moonSeat: Int?
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: CopasOptions
        var random: SeededGenerator
        public internal(set) var hands: [[Card]] = []
        public internal(set) var phase = Phase.play
        /// O que cada um escolheu passar, ou `nil` se ainda não escolheu. As cartas só andam no fim.
        public internal(set) var passed: [[Card]?] = [nil, nil, nil, nil]
        /// Todas as vazas da rodada; a última é a que está em andamento.
        public internal(set) var tricks: [Trick] = []
        public internal(set) var turn = 0
        public internal(set) var isHeartsBroken = false
        public internal(set) var scores = [0, 0, 0, 0]
        public internal(set) var handNumber = 1
        public internal(set) var results: [HandResult] = []
        /// Em uma sala, quem escolhe primeiro o que passar, contado a partir de quem olha. `nil` é o lugar 0.
        var firstToPass: Int?

        init(options: CopasOptions, random: SeededGenerator) {
            self.options = options
            self.random = random
        }

        /// Quantos lugares adiante as cartas vão nesta rodada; zero quando ninguém passa.
        public var passOffset: Int { options.passes ? [1, 3, 2, 0][(handNumber - 1) % 4] : 0 }

        public var isMatchOver: Bool { phase == .over && scores.max()! >= options.target.rawValue }
        /// Quem tem menos pontos. Mais de um em caso de empate.
        public var leaders: [Int] { scores.indices.filter { scores[$0] == scores.min()! } }

        /// Cartas que cada lugar levou nas vazas completas.
        public var taken: [[Card]] {
            var taken: [[Card]] = [[], [], [], []]
            for trick in tricks where trick.isComplete { taken[trick.winner!] += trick.plays.map(\.card) }
            return taken
        }

        /// Pontos da rodada até aqui, sem a lua.
        public var handPoints: [Int] { taken.map(options.points) }
        public var allCards: [Card] { hands.flatMap { $0 } + tricks.flatMap { $0.plays.map(\.card) } }
    }

    public static let rulesVersion = 1
    public static let defaultOptions = CopasOptions()
    public static let seatCount = 4

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var state = State(options: options, random: SeededGenerator(seed: seed))
        state.deal()
        return state
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        switch move {
        case .pass(let cards):
            guard state.phase == .pass, let seat = seatToMove(in: state)?.index, cards.count == 3,
                  Set(cards).count == 3, cards.allSatisfy(state.hands[seat].contains) else { return nil }
            next.passed[seat] = cards
            if next.passed.allSatisfy({ $0 != nil }) { next.exchange() }
        case .play(let card):
            guard legalCards(in: state).contains(card) else { return nil }
            next.play(card)
        case .nextHand:
            guard state.phase == .over, !state.isMatchOver else { return nil }
            next.handNumber += 1
            next.deal()
        }
        return next
    }

    /// As cartas que quem está na vez pode jogar.
    public static func legalCards(in state: State) -> [Card] {
        guard state.phase == .play else { return [] }
        return legalCards(
            hand: state.hands[state.turn], trick: state.tricks.last!, isFirstTrick: state.tricks.count == 1,
            isHeartsBroken: state.isHeartsBroken, options: state.options)
    }

    static func legalCards(
        hand: [Card], trick: Trick, isFirstTrick: Bool, isHeartsBroken: Bool, options: Options
    ) -> [Card] {
        guard let suit = trick.plays.first?.card.suit else {
            // O dois de paus abre a rodada.
            if isFirstTrick { return [.twoOfClubs] }
            let others = hand.filter { $0.suit != .hearts }
            return isHeartsBroken || others.isEmpty ? hand : others
        }
        let following = hand.filter { $0.suit == suit }
        if !following.isEmpty { return following }
        if isFirstTrick, !options.pointsOnFirstTrick {
            let harmless = hand.filter { !$0.isPenalty }
            if !harmless.isEmpty { return harmless }
        }
        return hand
    }

    public static func status(of state: State) -> GameStatus {
        guard state.isMatchOver else { return .playing }
        return .finished(.won(by: state.leaders.map { Seat($0) }))
    }

    /// A escolha dos outros e as cartas que caem na mesa não têm volta.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        switch move {
        case .nextHand: true
        // As cartas recebidas aparecem quando o último escolhe.
        case .pass: new.phase == .play
        case .play: old.turn != 0
        }
    }

    public static func seatToMove(in state: State) -> Seat? {
        if state.isMatchOver { return nil }
        return switch state.phase {
        case .pass: Seat((0..<4).map { ((state.firstToPass ?? 0) + $0) % 4 }.first { state.passed[$0] == nil }!)
        case .play: Seat(state.turn)
        // Entre uma rodada e outra, quem manda seguir é o jogador.
        case .over: Seat(0)
        }
    }
}

extension CopasRules.State {
    mutating func deal() {
        let deck = random.shuffled([Card].decks())
        hands = (0..<4).map { seat in Array(deck[(seat * 13)..<(seat * 13 + 13)]).sortedForCopas() }
        passed = [nil, nil, nil, nil]
        tricks = []
        isHeartsBroken = false
        if passOffset == 0 { start() } else { phase = .pass }
    }

    fileprivate mutating func exchange() {
        for seat in 0..<4 { hands[seat].removeAll(where: passed[seat]!.contains) }
        for seat in 0..<4 {
            let receiver = (seat + passOffset) % 4
            hands[receiver] = (hands[receiver] + passed[seat]!).sortedForCopas()
        }
        start()
    }

    private mutating func start() {
        phase = .play
        turn = hands.firstIndex { $0.contains(.twoOfClubs) }!
        tricks = [CopasRules.Trick(leader: turn)]
    }

    fileprivate mutating func play(_ card: Card) {
        hands[turn].removeAll { $0 == card }
        tricks[tricks.count - 1].plays.append(.init(seat: turn, card: card))
        if card.suit == .hearts || (options.queenBreaksHearts && card == .queenOfSpades) { isHeartsBroken = true }
        guard tricks[tricks.count - 1].isComplete else {
            turn = (turn + 1) % 4
            return
        }
        turn = tricks[tricks.count - 1].winner!
        if hands[turn].isEmpty { finish() } else { tricks.append(CopasRules.Trick(leader: turn)) }
    }

    private mutating func finish() {
        phase = .over
        var points = handPoints
        let moonSeat = taken.firstIndex { $0.count(where: \.isPenalty) == 14 }
        if let moonSeat {
            // O valete de ouros continua valendo para quem o levou.
            for seat in 0..<4 {
                switch options.moon {
                case .othersGain: points[seat] += seat == moonSeat ? -26 : 26
                case .selfLoses: points[seat] -= seat == moonSeat ? 52 : 0
                }
            }
        }
        for seat in 0..<4 { scores[seat] += points[seat] }
        results.append(.init(points: points, moonSeat: moonSeat))
    }

    /// Monta o começo de uma rodada sem troca, para testes. Devolve `nil` se as cartas não formam o baralho.
    public init?(options: CopasOptions, hands: [[Card]], scores: [Int] = [0, 0, 0, 0], seed: UInt64 = 1) {
        self.init(options: options, random: SeededGenerator(seed: seed))
        guard hands.count == 4, hands.allSatisfy({ $0.count == 13 }), scores.count == 4,
              Set(hands.flatMap { $0 }) == Set([Card].decks()) else { return nil }
        self.hands = hands
        self.scores = scores
        start()
    }
}

/// O que um lugar sabe: a própria mão, o que passou e recebeu, e todas as cartas que já caíram.
public struct CopasObservation: Equatable, Sendable {
    public let seat: Int
    public let options: CopasOptions
    public let phase: CopasRules.Phase
    public let turn: Int
    public let hand: [Card]
    public let handCounts: [Int]
    /// As cartas que este lugar passou, e para quem.
    public let passed: [Card]
    public let passOffset: Int
    public let tricks: [CopasRules.Trick]
    public let isHeartsBroken: Bool
    public let scores: [Int]
    public let handNumber: Int
}

extension CopasRules {
    public static func observation(of state: State, for seat: Seat) -> CopasObservation {
        CopasObservation(
            seat: seat.index, options: state.options, phase: state.phase, turn: state.turn,
            hand: state.hands[seat.index], handCounts: state.hands.map(\.count),
            passed: state.passed[seat.index] ?? [], passOffset: state.passOffset, tricks: state.tricks,
            isHeartsBroken: state.isHeartsBroken, scores: state.scores, handNumber: state.handNumber)
    }
}

extension [Card] {
    /// Paus, ouros, espadas e copas, para alternar as cores, com o ás no alto de cada naipe.
    func sortedForCopas() -> [Card] {
        let order: [Suit] = [.clubs, .diamonds, .spades, .hearts]
        return sorted { (order.firstIndex(of: $0.suit!)!, $0.power) < (order.firstIndex(of: $1.suit!)!, $1.power) }
    }
}
