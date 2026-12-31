import CardCore
import SuiteCore

/// O que um lugar sabe: a própria mão (se não for às cegas), a do parceiro na mão de dez e o que já foi
/// dito e mostrado à mesa. Não há aqui mãos alheias, cartas cobertas dos outros nem o resto do baralho.
public struct TrucoObservation: Equatable, Sendable {
    /// Uma carta na mesa; `card` é `nil` se alguém a jogou virada para baixo.
    public struct Play: Equatable, Sendable {
        public let seat: Int
        public let card: Card?
        public let isCovered: Bool
    }

    public struct Trick: Equatable, Sendable {
        public let leader: Int
        public let plays: [Play]
    }

    public let seat: Int
    public let options: TrucoOptions
    public let phase: TrucoRules.Phase
    public let turn: Int
    /// `nil` na mão de ferro às cegas: aí só se sabe a quantidade.
    public let hand: [Card]?
    public let partnerHand: [Card]?
    public let handCounts: [Int]
    public let vira: Card?
    public let tricks: [Trick]
    public let step: Int
    public let lastRaiser: Int?
    public let calls: [TrucoRules.Call]
    public let scores: [Int]
    public let games: [Int]
    public let habits: [TrucoRules.Habits]
    public let handNumber: Int
    public let starter: Int
    public let specialTeams: [Int]
    public let canRaise: Bool
    public let canCover: Bool
    /// Em uma sala, os lugares de pessoas.
    let people: [Int]?
}

extension TrucoRules {
    public static func observation(of state: State, for seat: Seat) -> TrucoObservation {
        let me = seat.index
        return TrucoObservation(
            seat: me, options: state.options, phase: state.phase, turn: state.turn,
            hand: state.isPlayedBlind ? nil : state.hands[me],
            partnerHand: state.seesPartner(me) ? state.hands[(me + 2) % 4] : nil,
            handCounts: state.hands.map(\.count), vira: state.vira,
            tricks: state.tricks.map { trick in
                .init(leader: trick.leader, plays: trick.plays.map {
                    .init(seat: $0.seat, card: $0.isCovered && $0.seat != me ? nil : $0.card, isCovered: $0.isCovered)
                })
            },
            step: state.step, lastRaiser: state.lastRaiser, calls: state.calls, scores: state.scores,
            games: state.games,
            habits: state.habits, handNumber: state.handNumber, starter: state.starter,
            specialTeams: state.specialTeams, canRaise: state.raiseStep(for: me) != nil, canCover: state.canCover, people: state.people)
    }
}

extension TrucoObservation {
    /// Cartas que este lugar já viu nesta mão.
    var seen: [Card] {
        (hand ?? []) + (partnerHand ?? []) + (vira.map { [$0] } ?? [])
            + tricks.flatMap { $0.plays.compactMap(\.card) }
    }
}

extension TrucoRules.State {
    /// Uma posição possível para quem tem esta observação: tudo o que ele não viu é sorteado.
    public init(imagining observation: TrucoObservation, random: inout SeededGenerator) {
        self.init(options: observation.options, random: SeededGenerator(seed: random.next()),
                  starter: observation.starter)
        let seen = Set(observation.seen)
        var hidden = random.shuffled(options.cards.filter { !seen.contains($0) })
        func take(_ count: Int) -> [Card] {
            defer { hidden.removeLast(count) }
            return Array(hidden.suffix(count))
        }
        hands = observation.handCounts.indices.map { seat in
            if seat == observation.seat, let hand = observation.hand { return hand }
            if seat == (observation.seat + 2) % 4, let hand = observation.partnerHand { return hand }
            return take(observation.handCounts[seat])
        }
        vira = observation.vira
        tricks = observation.tricks.map { trick in
            .init(leader: trick.leader, plays: trick.plays.map {
                .init(seat: $0.seat, card: $0.card ?? take(1)[0], isCovered: $0.isCovered)
            })
        }
        rest = hidden
        turn = observation.turn
        phase = observation.phase
        step = observation.step
        lastRaiser = observation.lastRaiser
        calls = observation.calls
        scores = observation.scores
        games = observation.games
        habits = observation.habits
        handNumber = observation.handNumber
        specialTeams = observation.specialTeams
        people = observation.people
    }

    /// Monta o começo de uma mão específica, para testes. Devolve `nil` se as cartas não servem.
    public init?(
        options: TrucoOptions, hands: [[Card]], vira: Card? = nil, starter: Int = 0, scores: [Int] = [0, 0],
        seed: UInt64 = 1
    ) {
        self.init(options: options, random: SeededGenerator(seed: seed), starter: starter)
        guard hands.count == options.seatCount, hands.allSatisfy({ $0.count == TrucoRules.handSize }),
              scores.count == 2, scores.allSatisfy({ (0..<TrucoOptions.target).contains($0) }),
              (vira != nil) == (options.manilhas == .vira) else { return nil }
        let used = hands.flatMap { $0 } + (vira.map { [$0] } ?? [])
        guard Set(used).count == used.count, Set(used).isSubset(of: options.cards) else { return nil }
        self.scores = scores
        deal()
        self.hands = hands
        self.vira = vira
        rest = options.cards.filter { !used.contains($0) }
    }
}
