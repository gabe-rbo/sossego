import CardCore
import SuiteCore

/// O que um lugar sabe: a própria mão e tudo o que já foi mostrado à mesa. Não há aqui mãos alheias, a
/// ordem do monte, os mortos nem o gerador.
public struct BuracoObservation: Equatable, Sendable {
    public let seat: Int
    public let options: BuracoOptions
    public let turn: Int
    public let phase: BuracoRules.Phase
    public let hand: [Card]
    public let handCounts: [Int]
    public let melds: [[Meld]]
    /// O lixo inteiro. No fechado só a de cima está à vista, mas todas foram descartadas na frente de
    /// todos; os níveis fracos não se lembram delas.
    public let pile: [Card]
    public let stockCount: Int
    public let mortoCount: Int
    public let tookMorto: [Bool]
    /// Cartas que cada um pegou do lixo e ainda não usou.
    public let known: [[Card]]
    public let scores: [Int]
    public let handNumber: Int
    public let starter: Int
    public let blocked: Card?
}

extension BuracoRules {
    public static func observation(of state: State, for seat: Seat) -> BuracoObservation {
        BuracoObservation(
            seat: seat.index, options: state.options, turn: state.turn, phase: state.phase,
            hand: state.hands[seat.index], handCounts: state.hands.map(\.count), melds: state.melds,
            pile: state.pile, stockCount: state.stock.count, mortoCount: state.mortos.count,
            tookMorto: state.tookMorto, known: state.known, scores: state.scores,
            handNumber: state.handNumber, starter: state.starter, blocked: state.blocked)
    }
}

extension BuracoRules.State {
    /// Uma posição possível para quem tem esta observação: as cartas que ele não viu são sorteadas entre as
    /// outras mãos, os mortos e o monte. A ordem em que o monte real está não entra na conta.
    public init(imagining observation: BuracoObservation, random: inout SeededGenerator) {
        self.init(options: observation.options, random: SeededGenerator(seed: random.next()),
                  starter: observation.starter)
        let visible = Set(observation.hand + observation.pile + observation.known.flatMap { $0 }
            + observation.melds.flatMap { $0 }.flatMap(\.cards))
        var hidden = random.shuffled([Card].decks(2, jokersPerDeck: options.jokers == .none ? 0 : 2)
            .filter { !visible.contains($0) })
        func take(_ count: Int) -> [Card] {
            defer { hidden.removeLast(count) }
            return Array(hidden.suffix(count))
        }
        hands = observation.handCounts.indices.map { seat in
            if seat == observation.seat { return observation.hand }
            let known = observation.known[seat]
            return known + take(observation.handCounts[seat] - known.count)
        }
        mortos = (0..<observation.mortoCount).map { _ in take(BuracoRules.handSize) }
        stock = hidden
        pile = observation.pile
        melds = observation.melds
        tookMorto = observation.tookMorto
        turn = observation.turn
        phase = observation.phase
        blocked = observation.blocked
        known = observation.known
        scores = observation.scores
        handNumber = observation.handNumber
        turns = Array(repeating: BuracoRules.TurnRecord(), count: options.seatCount)
    }

    /// Monta uma posição específica, para testes e exemplos. As cartas não citadas vão para o monte.
    /// Devolve `nil` se alguma carta se repete, falta uma mão ou um jogo baixado não vale.
    public init?(
        options: BuracoOptions, hands: [[Card]], melds: [[[Card]]] = [[], []], pile: [Card] = [],
        mortos: [[Card]]? = nil, tookMorto: [Bool] = [false, false], stockCount: Int? = nil,
        turn: Int = 0, phase: BuracoRules.Phase = .play, scores: [Int] = [0, 0], seed: UInt64 = 1
    ) {
        self.init(options: options, random: SeededGenerator(seed: seed), starter: 0)
        guard hands.count == options.seatCount, melds.count == 2, phase != .over,
              hands.allSatisfy({ !$0.isEmpty }) else { return nil }
        let arranged = melds.map { $0.compactMap { Meld.arrange($0, options: options) } }
        guard zip(arranged, melds).allSatisfy({ $0.count == $1.count }) else { return nil }
        self.hands = hands
        self.melds = arranged
        self.pile = pile
        self.tookMorto = tookMorto
        self.turn = turn
        self.phase = phase
        self.scores = scores
        let deck = [Card].decks(2, jokersPerDeck: options.jokers == .none ? 0 : 2)
        let used = hands.flatMap { $0 } + pile + melds.flatMap { $0 }.flatMap { $0 } + (mortos ?? []).flatMap { $0 }
        guard Set(used).count == used.count, Set(used).isSubset(of: deck) else { return nil }
        let taken = Set(used)
        var rest = random.shuffled(deck.filter { !taken.contains($0) })
        if let mortos {
            self.mortos = mortos
        } else {
            for _ in 0..<(2 - tookMorto.count { $0 }) {
                guard rest.count >= 11 else { return nil }
                self.mortos.append(Array(rest.suffix(11)))
                rest.removeLast(11)
            }
        }
        // Encurtar o monte tira cartas do jogo; só serve para testar o fim dele.
        stock = stockCount.map { Array(rest.prefix($0)) } ?? rest
        known = Array(repeating: [], count: options.seatCount)
        turns = Array(repeating: BuracoRules.TurnRecord(), count: options.seatCount)
    }
}
