import CardCore
import SuiteCore

public enum TrucoRules: MultiplayerRules {
    public typealias Options = TrucoOptions
    public typealias Observation = TrucoObservation

    public enum Move: Codable, Equatable, Sendable {
        /// Joga a carta que está nesta posição da mão. É a posição, e não a carta, porque na mão de ferro
        /// quem joga não sabe qual é.
        case play(Int, covered: Bool = false)
        /// Pede truco ou o degrau seguinte. Vale na vez de jogar e como resposta a um pedido.
        case raise
        /// Aceita o aumento, ou decide jogar a mão de dez.
        case accept
        case run
        case nextHand
    }

    public static let rulesVersion = 1
    public static let defaultOptions = TrucoOptions()
    public static let handSize = 3

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var random = SeededGenerator(seed: seed)
        let starter = random.int(below: options.seatCount)
        var state = State(options: options, random: random, starter: starter)
        state.deal()
        return state
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        switch move {
        case .play(let index, let covered):
            guard state.phase == .play, state.hands[state.turn].indices.contains(index),
                  !covered || state.canCover else { return nil }
            next.playCard(at: index, covered: covered)
        case .raise:
            guard let seat = seatToMove(in: state)?.index, let step = state.raiseStep(for: seat) else { return nil }
            next.raise(to: step, by: seat)
        case .accept, .run:
            guard state.phase == .answer || state.phase == .special, let seat = seatToMove(in: state)?.index else {
                return nil
            }
            next.answer(move == .accept, by: seat)
        case .nextHand:
            guard state.phase == .over, !state.isMatchOver else { return nil }
            next.handNumber += 1
            if state.isGameOver { next.scores = [0, 0] }
            next.starter = (state.starter + 1) % state.options.seatCount
            next.deal()
        }
        return next
    }

    public static func status(of state: State) -> GameStatus {
        guard let winner = state.winner else { return .playing }
        return .finished(.won(by: (0..<state.options.seatCount)
            .filter { state.options.team(of: $0) == winner }.map { Seat($0) }))
    }

    /// Tudo o que um adversário ou o parceiro faz mostra algo: uma carta, um blefe ou uma resposta. As cartas
    /// novas da próxima mão também, e a própria carta quando se joga às cegas.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        move == .nextHand || old.isPlayedBlind || seatToMove(in: old) != Seat(0)
    }

    public static func seatToMove(in state: State) -> Seat? {
        if state.isMatchOver { return nil }
        switch state.phase {
        case .play: return Seat(state.turn)
        case .answer:
            let caller = state.calls.last!.seat
            return Seat(state.speaker(for: 1 - state.options.team(of: caller), after: caller))
        case .special:
            let before = (state.starter + state.options.seatCount - 1) % state.options.seatCount
            return Seat(state.speaker(for: state.specialTeam!, after: before))
        // Entre uma mão e outra, quem manda seguir é o jogador.
        case .over: return Seat(0)
        }
    }

    public static func legalMoves(in state: State) -> [Move] {
        var moves: [Move] = []
        switch state.phase {
        case .over: return state.isMatchOver ? [] : [.nextHand]
        case .special, .answer: moves = [.accept, .run]
        case .play:
            moves = state.hands[state.turn].indices.map { .play($0) }
            if state.canCover { moves += state.hands[state.turn].indices.map { .play($0, covered: true) } }
        }
        if let seat = seatToMove(in: state)?.index, state.raiseStep(for: seat) != nil { moves.append(.raise) }
        return moves
    }
}

extension TrucoRules.State {
    mutating func deal() {
        var deck = random.shuffled(options.cards)
        hands = (0..<options.seatCount).map { _ in
            defer { deck.removeLast(TrucoRules.handSize) }
            return Array(deck.suffix(TrucoRules.handSize))
        }
        vira = options.manilhas == .vira ? deck.removeLast() : nil
        rest = deck
        tricks = [TrucoRules.Trick(leader: starter)]
        turn = starter
        step = 0
        lastRaiser = nil
        calls = []
        result = nil
        specialTeams = scores.indices.filter { scores[$0] >= options.specialScore }
        if !options.hasSpecialHand, specialTeams.count == 1 { specialTeams = [] }
        phase = specialTeam == nil ? .play : .special
        if specialTeams.isEmpty { for team in 0...1 { habits[team].hands += 1 } }
    }

    fileprivate mutating func playCard(at index: Int, covered: Bool) {
        let card = hands[turn].remove(at: index)
        tricks[tricks.count - 1].plays.append(.init(seat: turn, card: card, isCovered: covered))
        guard tricks[tricks.count - 1].plays.count == options.seatCount else {
            turn = (turn + 1) % options.seatCount
            return
        }
        let results = finishedTricks
        switch TrucoRules.outcome(of: results.map(\.team)) {
        case .undecided:
            turn = results.last!.nextLeader
            tricks.append(TrucoRules.Trick(leader: turn))
        case .won(let team): finish(team: team, points: stake)
        case .tied:
            finish(team: options.allTied == .first ? options.team(of: starter) : nil, points: stake)
        }
    }

    fileprivate mutating func raise(to newStep: Int, by seat: Int) {
        let team = options.team(of: seat)
        // Pedir seis em resposta a um truco também aceita o truco.
        step = newStep - 1
        if !calls.contains(where: { $0.kind == .raise && options.team(of: $0.seat) == team }) {
            habits[team].raisedHands += 1
        }
        if phase == .answer { habits[team].faced += 1 }
        lastRaiser = team
        calls.append(.init(seat: seat, kind: .raise, step: newStep, trick: tricks.count - 1))
        phase = .answer
    }

    fileprivate mutating func answer(_ accepts: Bool, by seat: Int) {
        let team = options.team(of: seat)
        let isSpecial = phase == .special
        calls.append(.init(seat: seat, kind: accepts ? .accept : .run, step: isSpecial ? 0 : step + 1,
                           trick: tricks.count - 1))
        if !isSpecial {
            habits[team].faced += 1
            if !accepts { habits[team].ran += 1 }
        }
        if accepts {
            // A mão de dez aceita já vale o truco.
            step += 1
            phase = .play
        } else {
            finish(team: 1 - team, points: stake, byRunning: true)
        }
    }

    private mutating func finish(team: Int?, points: Int, byRunning: Bool = false) {
        result = .init(team: team, points: team == nil ? 0 : points, byRunning: byRunning)
        if let team {
            scores[team] = min(TrucoOptions.target, scores[team] + points)
            if isGameOver { games[team] += 1 }
        }
        phase = .over
    }
}
