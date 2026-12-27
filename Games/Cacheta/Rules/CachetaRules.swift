import CardCore
import SuiteCore

public enum CachetaRules: MultiplayerRules {
    public typealias Options = CachetaOptions
    public typealias Observation = CachetaObservation

    public enum Move: Codable, Equatable, Sendable {
        case drawStock
        case takeDiscard
        case discard(Card)
        /// Bate com o que tem na mão ou, fora da vez, com a carta que acabou de cair.
        case knock
        /// Deixa passar a carta com que bateria.
        case pass
        case nextHand
    }

    public enum Phase: String, Codable, Sendable { case draw, discard, claim, over }

    public struct HandResult: Codable, Equatable, Sendable {
        /// `nil` quando o monte acabou e ninguém bateu.
        public let winner: Int?
        public let win: CachetaWin?
        /// Pontos que cada um dos outros perdeu.
        public let cost: Int
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: CachetaOptions
        var random: SeededGenerator
        public internal(set) var hands: [[Card]] = []
        public internal(set) var stock: [Card] = []
        /// O lixo; a última é a de cima.
        public internal(set) var pile: [Card] = []
        public internal(set) var vira: Card
        /// Curingas que passaram pelo lixo e agora são cartas comuns.
        public internal(set) var plain: Set<Card> = []
        /// Cartas que cada lugar pegou do lixo e ainda tem. Todos viram.
        public internal(set) var pickups: [[Card]] = []
        /// A carta que quem está na vez acabou de pegar do lixo; não pode voltar na mesma jogada.
        public internal(set) var justTaken: Card?
        public internal(set) var phase = Phase.draw
        public internal(set) var turn = 0
        /// Quem ainda pode bater com a carta de cima do lixo, na ordem da mesa.
        var claimants: [Int] = []
        public internal(set) var starter: Int
        public internal(set) var lives: [Int]
        public internal(set) var handNumber = 1
        public internal(set) var result: HandResult?
        /// Em uma sala, os lugares de pessoas, em ordem. `nil` quando só o lugar 0 é de alguém.
        var people: [Int]?

        public var seatCount: Int { options.players }
        public func isAlive(_ seat: Int) -> Bool { lives[seat] > 0 }
        /// A partida termina quando sobra um, ou quando o jogador sai: ninguém fica assistindo. Em uma sala ela segue
        /// enquanto alguma pessoa estiver jogando.
        public var isMatchOver: Bool {
            phase == .over && (!(people ?? [0]).contains(where: isAlive) || lives.count { $0 > 0 } == 1)
        }
        public var leaders: [Int] { lives.indices.filter { lives[$0] == lives.max()! } }

        public func isWild(_ card: Card) -> Bool { options.isWild(card, vira: vira) && !plain.contains(card) }
        /// A batida com as dez cartas de quem acabou de comprar.
        public func win(for seat: Int) -> CachetaWin? { CachetaWin.find(hands[seat], isWild: isWild) }
        /// Os jogos já prontos na mão, para arrumá-la na tela.
        public func readyMelds(for seat: Int) -> [[Card]] {
            let hand = hands[seat]
            let slots = hand.map { CachetaSolver.Slot($0, isWild: isWild($0)) }
            return CachetaSolver(slots).readyMelds().map { mask in
                CachetaWin.arrange(hand.indices.filter { mask >> $0 & 1 == 1 }.map { (hand[$0], slots[$0].isWild) })
            }
        }
        public var allCards: [Card] { hands.flatMap { $0 } + stock + pile + [vira] }

        func next(after seat: Int) -> Int {
            var next = seat
            repeat { next = (next + 1) % seatCount } while !isAlive(next)
            return next
        }
    }

    public static let rulesVersion = 1
    public static let defaultOptions = CachetaOptions()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var random = SeededGenerator(seed: seed)
        let starter = random.int(below: options.players)
        var state = State(
            options: options, random: random, vira: Card(.ace, .clubs), starter: starter,
            lives: Array(repeating: options.lives.rawValue, count: options.players))
        state.deal()
        return state
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        switch move {
        case .drawStock:
            guard state.phase == .draw else { return nil }
            next.hands[state.turn].append(next.stock.removeLast())
            next.phase = .discard
        case .takeDiscard:
            guard state.phase == .draw, let card = state.pile.last else { return nil }
            next.take(card, for: state.turn)
            next.justTaken = card
            next.phase = .discard
        case .discard(let card):
            guard state.phase == .discard, card != state.justTaken, state.hands[state.turn].contains(card) else { return nil }
            next.discard(card)
        case .knock:
            switch state.phase {
            case .discard: break
            case .claim: next.take(state.pile.last!, for: state.claimants[0])
            case .draw, .over: return nil
            }
            let seat = state.phase == .claim ? state.claimants[0] : state.turn
            guard let win = next.win(for: seat) else { return nil }
            next.finish(winner: seat, win: win)
        case .pass:
            guard state.phase == .claim else { return nil }
            next.claimants.removeFirst()
            if next.claimants.isEmpty { next.startTurn() }
        case .nextHand:
            guard state.phase == .over, !state.isMatchOver else { return nil }
            next.handNumber += 1
            next.starter = next.next(after: next.starter)
            next.deal()
        }
        return next
    }

    /// Todas as jogadas legais.
    public static func legalMoves(in state: State) -> [Move] {
        switch state.phase {
        case .draw: state.pile.isEmpty ? [.drawStock] : [.drawStock, .takeDiscard]
        case .discard:
            (state.win(for: state.turn) == nil ? [] : [.knock])
                + state.hands[state.turn].filter { $0 != state.justTaken }.map(Move.discard)
        case .claim: [.knock, .pass]
        case .over: state.isMatchOver ? [] : [.nextHand]
        }
    }

    public static func status(of state: State) -> GameStatus {
        state.isMatchOver ? .finished(.won(by: state.leaders.map { Seat($0) })) : .playing
    }

    /// Só o que o próprio jogador faz com cartas que já via pode ser desfeito.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        if seatToMove(in: old)?.index != 0 { return true }
        return switch move {
        case .drawStock, .knock, .nextHand: true
        case .takeDiscard, .discard, .pass: false
        }
    }

    public static func seatToMove(in state: State) -> Seat? {
        if state.isMatchOver { return nil }
        return switch state.phase {
        case .draw, .discard: Seat(state.turn)
        case .claim: Seat(state.claimants[0])
        // Entre uma rodada e outra, quem manda seguir é o jogador.
        case .over: Seat(0)
        }
    }
}

extension CachetaRules.State {
    mutating func deal() {
        stock = random.shuffled([Card].decks(2))
        vira = stock.removeLast()
        hands = lives.map { lives in lives > 0 ? (0..<9).map { _ in stock.removeLast() } : [] }
        pile = []
        plain = []
        pickups = lives.map { _ in [] }
        justTaken = nil
        claimants = []
        result = nil
        turn = starter
        phase = .draw
    }

    fileprivate mutating func take(_ card: Card, for seat: Int) {
        pile.removeLast()
        hands[seat].append(card)
        pickups[seat].append(card)
    }

    fileprivate mutating func discard(_ card: Card) {
        hands[turn].removeAll { $0 == card }
        pickups[turn].removeAll { $0 == card }
        pile.append(card)
        justTaken = nil
        if options.discardedWildIsPlain, options.isWild(card, vira: vira) { plain.insert(card) }
        if options.claimsOutOfTurn {
            var seat = next(after: turn)
            while seat != turn {
                if CachetaWin.find(hands[seat] + [card], isWild: isWild) != nil { claimants.append(seat) }
                seat = next(after: seat)
            }
        }
        if claimants.isEmpty { startTurn() } else { phase = .claim }
    }

    /// Passa a vez depois de um descarte. Sem monte, a rodada acaba sem vencedor.
    fileprivate mutating func startTurn() {
        turn = next(after: turn)
        phase = .draw
        if stock.isEmpty { finish(winner: nil, win: nil) }
    }

    fileprivate mutating func finish(winner: Int?, win: CachetaWin?) {
        let cost = win.map { $0.usesTen && options.tenCardsCostTwo ? 2 : 1 } ?? 0
        if let winner {
            for seat in lives.indices where seat != winner && isAlive(seat) { lives[seat] = max(0, lives[seat] - cost) }
        }
        claimants = []
        phase = .over
        result = .init(winner: winner, win: win, cost: cost)
    }
}

/// O que um lugar sabe: a própria mão, o lixo inteiro, a vira e o que cada um pegou do lixo.
public struct CachetaObservation: Equatable, Sendable {
    public let seat: Int
    public let options: CachetaOptions
    public let phase: CachetaRules.Phase
    public let turn: Int
    public let hand: [Card]
    public let handCounts: [Int]
    public let pile: [Card]
    public let vira: Card
    public let plain: Set<Card>
    public let pickups: [[Card]]
    public let justTaken: Card?
    public let stockCount: Int
    public let lives: [Int]
    public let handNumber: Int

    func isWild(_ card: Card) -> Bool { options.isWild(card, vira: vira) && !plain.contains(card) }
}

extension CachetaRules {
    public static func observation(of state: State, for seat: Seat) -> CachetaObservation {
        CachetaObservation(
            seat: seat.index, options: state.options, phase: state.phase, turn: state.turn,
            hand: state.hands[seat.index], handCounts: state.hands.map(\.count), pile: state.pile, vira: state.vira,
            plain: state.plain, pickups: state.pickups, justTaken: state.justTaken, stockCount: state.stock.count,
            lives: state.lives, handNumber: state.handNumber)
    }
}
