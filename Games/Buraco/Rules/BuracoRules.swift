import CardCore
import SuiteCore

/// Buraco com dois baralhos, dois mortos e regras personalizáveis. O jogador humano é sempre o lugar 0;
/// em duplas, o parceiro dele é o lugar 2.
public enum BuracoRules: MultiplayerRules {
    public typealias Options = BuracoOptions

    /// Cartas baixadas de uma vez: um jogo novo ou o aumento de um jogo do próprio lado.
    public struct Play: Codable, Hashable, Sendable {
        public var cards: [Card]
        /// Posição em `melds` do lado, ou `nil` para um jogo novo.
        public var onto: Int?

        public init(_ cards: [Card], onto: Int? = nil) {
            self.cards = cards
            self.onto = onto
        }
    }

    public enum Move: Codable, Hashable, Sendable {
        case draw
        /// Levar todo o lixo. No fechado, a primeira baixada usa a carta de cima com cartas da mão; no
        /// aberto, a lista é vazia.
        case takePile([Play])
        case lay([Play])
        case discard(Card)
        /// Dá as cartas da próxima rodada, depois do placar.
        case nextHand
    }

    /// Regras novas não mudam o sentido das partidas antigas: veja `BuracoOptionsCoding`.
    public static let rulesVersion = 1
    public static let defaultOptions = Options.closed
    static let mortoSize = 11

    // MARK: Dar as cartas

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var random = SeededGenerator(seed: seed)
        let starter = random.int(below: options.seatCount)
        var state = State(options: options, random: random, starter: starter)
        deal(&state)
        return state
    }

    private static func deal(_ state: inout State) {
        var deck = state.random.shuffled(state.options.deck)
        func take(_ count: Int) -> [Card] {
            defer { deck.removeLast(count) }
            return Array(deck.suffix(count))
        }
        let seats = state.options.seatCount
        state.hands = (0..<seats).map { _ in take(state.options.handSize) }
        state.mortos = [take(mortoSize), take(mortoSize)]
        state.stock = deck
        state.pile = []
        state.melds = [[], []]
        state.tookMorto = [false, false]
        state.turn = state.starter
        state.phase = .draw
        state.blocked = nil
        state.known = Array(repeating: [], count: seats)
        state.turns = Array(repeating: TurnRecord(), count: seats)
    }

    // MARK: Jogadas

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        let isLegal = switch move {
        case .draw: draw(&next)
        case .takePile(let plays): takePile(plays, &next)
        case .lay(let plays): next.phase == .play && !plays.isEmpty && lay(plays, &next) && settle(&next)
        case .discard(let card): discard(card, &next)
        case .nextHand: nextHand(&next)
        }
        return isLegal ? next : nil
    }

    private static func draw(_ state: inout State) -> Bool {
        guard state.phase == .draw, let card = state.stock.popLast() else { return false }
        state.turns[state.turn] = TurnRecord()
        state.hands[state.turn].append(card)
        state.phase = .play
        return true
    }

    private static func takePile(_ plays: [Play], _ state: inout State) -> Bool {
        guard state.phase == .draw, let top = state.pile.last else { return false }
        let seat = state.turn
        let pile = state.pile
        state.turns[seat] = TurnRecord(takenFromPile: pile.count)
        state.pile = []
        state.phase = .play
        switch state.options.pile {
        case .open:
            guard plays.isEmpty else { return false }
            state.hands[seat] += pile
            state.known[seat] += pile
            if pile.count == 1 { state.blocked = top }
            return true
        case .closed:
            guard let first = plays.first, first.cards.contains(top),
                  first.onto == nil || state.options.pileFitsMelds,
                  first.onto == nil || first.cards.count > 1 || !state.options.pileNeedsHandCard else { return false }
            // Só depois de usar a de cima é que o resto do lixo vai para a mão.
            state.hands[seat].append(top)
            guard lay(plays, &state) else { return false }
            state.hands[seat] += pile.dropLast()
            state.known[seat] += pile.dropLast()
            return settle(&state)
        }
    }

    private static func lay(_ plays: [Play], _ state: inout State) -> Bool {
        let team = state.team, seat = state.turn
        if state.needsOpening(team: team) {
            guard state.options.points(plays.flatMap(\.cards)) >= state.options.openingMinimum else { return false }
        }
        for play in plays {
            guard !play.cards.isEmpty else { return false }
            for card in play.cards {
                guard let index = state.hands[seat].firstIndex(of: card) else { return false }
                state.hands[seat].remove(at: index)
                state.known[seat].removeAll { $0 == card }
            }
            if let index = play.onto {
                guard state.melds[team].indices.contains(index),
                      let meld = state.melds[team][index].adding(play.cards, options: state.options)
                else { return false }
                state.melds[team][index] = meld
            } else {
                guard let meld = Meld.arrange(play.cards, options: state.options) else { return false }
                state.melds[team].append(meld)
            }
            state.turns[seat].laid += play.cards.count
        }
        return true
    }

    /// Depois de baixar: pega o morto ou bate, se a mão acabou. Recusa ficar com uma mão que não dá para
    /// terminar, então sempre existe um descarte legal.
    private static func settle(_ state: inout State) -> Bool {
        let team = state.team
        switch state.hands[state.turn].count {
        case 0:
            if state.canTakeMorto(team: team) {
                takeMorto(&state)
                return true
            }
            guard state.canGoOut(team: team), !state.options.mustDiscardToGoOut else { return false }
            finishHand(&state, wentOut: state.turn)
            return true
        case 1: return state.canTakeMorto(team: team) || state.canGoOut(team: team)
        default: return true
        }
    }

    private static func takeMorto(_ state: inout State) {
        state.hands[state.turn] = state.mortos.removeLast()
        state.tookMorto[state.team] = true
        state.turns[state.turn].tookMorto = true
        state.blocked = nil
    }

    private static func discard(_ card: Card, _ state: inout State) -> Bool {
        let seat = state.turn, team = state.team
        guard state.phase == .play, let index = state.hands[seat].firstIndex(of: card),
              card != state.blocked || state.hands[seat].count == 1 else { return false }
        state.hands[seat].remove(at: index)
        state.known[seat].removeAll { $0 == card }
        state.pile.append(card)
        state.turns[seat].discard = card
        if state.hands[seat].isEmpty {
            if state.canTakeMorto(team: team) {
                takeMorto(&state)
            } else if state.canGoOut(team: team) {
                finishHand(&state, wentOut: seat)
                return true
            } else {
                return false
            }
        }
        state.blocked = nil
        if state.stock.isEmpty {
            // Um morto que ninguém pegou vira monte. Sem ele, ou sem essa regra, a rodada acaba aqui.
            guard state.options.mortoBecomesStock, let morto = state.mortos.popLast() else {
                finishHand(&state, wentOut: nil)
                return true
            }
            state.stock = morto
        }
        state.turn = (seat + 1) % state.options.seatCount
        state.phase = .draw
        return true
    }

    private static func finishHand(_ state: inout State, wentOut: Int?) {
        let result = state.result(wentOut: wentOut)
        for team in 0..<2 { state.scores[team] += result.teams[team].total }
        state.results.append(result)
        state.phase = .over
        state.blocked = nil
    }

    private static func nextHand(_ state: inout State) -> Bool {
        guard state.phase == .over, !state.isMatchOver else { return false }
        state.starter = (state.starter + 1) % state.options.seatCount
        state.handNumber += 1
        deal(&state)
        return true
    }

    // MARK: Contrato

    public static func status(of state: State) -> GameStatus {
        guard state.isMatchOver else { return .playing }
        guard let winner = state.winner else { return .finished(.draw) }
        return .finished(.won(by: (0..<state.options.seatCount).filter { $0 % 2 == winner }.map(Seat.init)))
    }

    /// Desfazer serve para arrumar os próprios jogos. Não volta para antes de ver uma carta comprada, um morto,
    /// o placar da rodada ou o que os outros fizeram com a mão deles.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        if new.phase == .over || new.tookMorto != old.tookMorto { return true }
        switch move {
        case .draw: return old.turn == 0
        case .takePile, .lay, .discard: return old.turn != 0
        case .nextHand: return true
        }
    }

    /// Entre rodadas, quem decide é o jogador humano: ele vê o placar e pede a próxima.
    public static func seatToMove(in state: State) -> Seat? {
        if state.isMatchOver { return nil }
        return Seat(state.phase == .over ? 0 : state.turn)
    }
}
