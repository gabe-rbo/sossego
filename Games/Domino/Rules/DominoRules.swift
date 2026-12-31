import SuiteCore

public enum DominoRules: MultiplayerRules {
    public typealias Options = DominoOptions
    public typealias State = DominoState
    public typealias Observation = DominoObservation

    public enum Move: Codable, Hashable, Sendable {
        case play(DominoTile, DominoEnd)
        case draw
        case pass
        case nextRound
    }

    public static let rulesVersion = 1
    public static let defaultOptions = DominoOptions()

    public static func newGame(options: Options, seed: UInt64) throws -> DominoState {
        DominoState(options: options, random: SeededGenerator(seed: seed))
    }

    public static func applying(_ move: Move, to state: DominoState) -> DominoState? { state.applying(move) }

    public static func status(of state: DominoState) -> GameStatus {
        guard let winner = state.winner else { return .playing }
        return .finished(.won(by: (0..<state.options.seatCount)
            .filter { state.options.team(of: $0) == winner }.map { Seat($0) }))
    }

    /// Mostram algo novo as jogadas dos outros, a peça comprada, a próxima mão e a batida, que abre todas as mãos.
    public static func reveals(_ move: Move, from old: DominoState, to new: DominoState) -> Bool {
        move == .draw || move == .nextRound || old.turn != 0 || new.phase == .over
    }

    public static func seatToMove(in state: DominoState) -> Seat? {
        guard state.winner == nil else { return nil }
        // Entre uma rodada e outra, quem manda seguir é o jogador.
        return Seat(state.phase == .over ? 0 : state.turn)
    }

    public static func observation(of state: DominoState, for seat: Seat) -> DominoObservation {
        DominoObservation(
            options: state.options, seat: seat.index, hand: state.hands[seat.index], handCounts: state.hands.map(\.count),
            stockCount: state.stock.count, line: state.line, events: state.events, openedByRule: state.openedByRule,
            legalMoves: seatToMove(in: state) == seat ? state.legalMoves : [])
    }
}

/// O que se vê de um lugar: a própria mão, a mesa, quantas peças os outros têm e o que cada um já fez.
public struct DominoObservation: Hashable, Sendable {
    public let options: DominoOptions
    public let seat: Int
    public let hand: [DominoTile]
    public let handCounts: [Int]
    public let stockCount: Int
    public let line: DominoLine
    public let events: [DominoEvent]
    public let openedByRule: Bool
    public let legalMoves: [DominoRules.Move]
}

/// Algo que todos na mesa viram nesta rodada.
public struct DominoEvent: Codable, Hashable, Sendable {
    public enum Action: Codable, Hashable, Sendable {
        case played(DominoTile, DominoEnd)
        /// Comprou uma peça, que os outros não veem.
        case drew
        case passed
    }

    public let seat: Int
    public let action: Action
    /// Os números das pontas antes disto. Vazio na abertura.
    public let ends: [Int]
    /// O que a peça marcou na hora, quando as pontas valem pontos.
    public internal(set) var points: Int {
        get { marked ?? 0 }
        set { marked = newValue == 0 ? nil : newValue }
    }
    /// Fica de fora quando a peça não marcou nada, como nos arquivos da versão 0.1.0.
    private var marked: Int?

    init(seat: Int, action: Action, ends: [Int], points: Int = 0) {
        self.seat = seat
        self.action = action
        self.ends = ends
        self.points = points
    }
}

public struct DominoResult: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case simple
        /// Bateu com uma carroça.
        case double
        /// A última peça servia nas duas pontas.
        case bothEnds
        /// Uma carroça que servia nas duas pontas.
        case crossed
        case blocked

        var points: Int {
            switch self {
            case .simple, .blocked: 1
            case .double: 2
            case .bothEnds: 3
            case .crossed: 4
            }
        }
    }

    public let kind: Kind
    /// O lado que venceu, ou `nil` se o jogo trancou e empatou.
    public let team: Int?
    /// Quem bateu ou, no jogo trancado, quem trancou.
    public let seat: Int
    public let points: Int
    /// O que sobrou em cada mão.
    public let pips: [Int]
}

public struct DominoState: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case play
        /// A rodada acabou e as mãos estão abertas.
        case over
    }

    public let options: DominoOptions
    public internal(set) var hands: [[DominoTile]] = []
    /// A próxima peça a comprar é a última.
    var stock: [DominoTile] = []
    public internal(set) var line = DominoLine()
    public internal(set) var turn = 0
    public internal(set) var phase = Phase.play
    public internal(set) var events: [DominoEvent] = []
    public internal(set) var roundNumber = 0
    /// A peça que abre a rodada, quando não é escolha de quem sai.
    public internal(set) var openingTile: DominoTile?
    /// A abertura foi obrigada pela maior carroça, o que diz algo sobre as mãos.
    public internal(set) var openedByRule = false
    /// Pontos de cada lado.
    public internal(set) var scores: [Int]
    public internal(set) var result: DominoResult?
    var random: SeededGenerator

    init(options: DominoOptions, random: SeededGenerator) {
        self.options = options
        self.random = random
        scores = Array(repeating: 0, count: options.table.teamCount)
        deal(opener: nil)
    }

    /// Uma rodada montada, para testes. A mesa já tem `line` e as mãos são estas.
    init(options: DominoOptions, hands: [[DominoTile]], stock: [DominoTile] = [], played: [(DominoTile, DominoEnd)],
         turn: Int, scores: [Int]? = nil) {
        self.init(options: options, random: SeededGenerator(seed: 1))
        self.hands = hands
        self.stock = stock
        self.turn = turn
        if let scores { self.scores = scores }
        openingTile = nil
        openedByRule = false
        for (tile, end) in played { line.place(tile, end, seat: 0) }
    }

    public var stockCount: Int { stock.count }
    /// Decide-se no fim de uma rodada: quem chegou lá com mais pontos. Um empate na frente pede outra rodada.
    public var winner: Int? {
        let best = scores.max()!
        guard phase == .over, best >= options.target else { return nil }
        let leaders = scores.indices.filter { scores[$0] == best }
        return leaders.count == 1 ? leaders[0] : nil
    }

    public func canPlay(_ tile: DominoTile) -> Bool {
        phase == .play && (openingTile == nil || openingTile == tile) && line.fits(tile)
    }

    /// Já comprou nesta vez.
    private var hasDrawn: Bool { events.last?.action == .drew && events.last?.seat == turn }

    private var mayDraw: Bool {
        options.canDraw && !stock.isEmpty && (options.stock == .drawUntilFits || !hasDrawn)
    }

    public var legalMoves: [DominoRules.Move] {
        guard winner == nil else { return [] }
        guard phase == .play else { return [.nextRound] }
        let plays = hands[turn].filter(canPlay).flatMap { tile in
            DominoEnd.allCases.filter { line.fits(tile, $0) }.map { DominoRules.Move.play(tile, $0) }
        }
        if !plays.isEmpty { return plays }
        return mayDraw ? [.draw] : [.pass]
    }

    func applying(_ move: DominoRules.Move) -> DominoState? {
        guard legalMoves.contains(move) else { return nil }
        var next = self
        switch move {
        case .play(let tile, let end):
            next.record(.played(tile, end))
            next.hands[turn].removeAll { $0 == tile }
            next.line.place(tile, end, seat: turn)
            next.openingTile = nil
            if options.scoring == .ends {
                let points = next.line.endsPoints
                next.scores[options.team(of: turn)] += points
                next.events[next.events.count - 1].points = points
            }
            if next.hands[turn].isEmpty {
                next.finish(strike(with: tile), team: options.team(of: turn), seat: turn)
            } else {
                next.passTurn()
            }
        case .draw:
            next.record(.drew)
            next.hands[turn].append(next.stock.removeLast())
        case .pass:
            next.record(.passed)
            next.passTurn()
        case .nextRound:
            next.deal(opener: options.opener == .winner ? turn : nil)
        }
        return next
    }

    private mutating func record(_ action: DominoEvent.Action) {
        events.append(DominoEvent(seat: turn, action: action, ends: [line.left, line.right].compactMap { $0 }))
    }

    private mutating func passTurn() {
        let last = turn
        turn = (turn + 1) % options.seatCount
        let isStuck = !hands.joined().contains { line.fits($0) } && !(options.canDraw && !stock.isEmpty)
        if isStuck { block(by: events.last { if case .played = $0.action { true } else { false } }?.seat ?? last) }
    }

    /// O tipo de batida com esta peça, antes de ela ir para a mesa.
    private func strike(with tile: DominoTile) -> DominoResult.Kind {
        guard let left = line.left, let right = line.right else { return .simple }
        if tile.isDouble { return left == right ? .crossed : .double }
        return left != right && tile.has(left) && tile.has(right) ? .bothEnds : .simple
    }

    private func pips(of seat: Int) -> Int { hands[seat].reduce(0) { $0 + $1.pips } }

    private mutating func block(by locker: Int) {
        let pips = hands.indices.map(pips)
        let byTeam = scores.indices.map { team in
            let mine = pips.indices.filter { options.team(of: $0) == team }.map { pips[$0] }
            return options.blockedCount == .team ? mine.reduce(0, +) : mine.min()!
        }
        let least = byTeam.min()!
        var tied = byTeam.indices.filter { byTeam[$0] == least }
        if tied.count > 1, options.blockedTie == .lockerLoses { tied.removeAll { $0 == options.team(of: locker) } }
        finish(.blocked, team: tied.count == 1 ? tied[0] : nil, seat: locker)
    }

    /// Deixa em `turn` quem abre a próxima rodada, se for a vez do vencedor.
    private mutating func finish(_ kind: DominoResult.Kind, team: Int?, seat: Int) {
        let pips = hands.indices.map(pips)
        var points = 0
        if let team {
            points = options.scoring == .strikes ? kind.points
                : pips.indices.filter { options.team(of: $0) != team }.reduce(0) { $0 + pips[$1] }
            if options.scoring == .ends { points -= points % 5 }
            scores[team] += points
            turn = kind == .blocked
                ? pips.indices.filter { options.team(of: $0) == team }.min { pips[$0] < pips[$1] }! : seat
        } else {
            // Sem vencedor, abre de novo quem abriu.
            turn = events[0].seat
        }
        result = DominoResult(kind: kind, team: team, seat: seat, points: points, pips: pips)
        phase = .over
    }

    private mutating func deal(opener: Int?) {
        var tiles: [DominoTile] = []
        repeat {
            tiles = random.shuffled(DominoTile.all)
            hands = (0..<options.seatCount).map { _ in
                defer { tiles.removeLast(DominoOptions.handSize) }
                return Array(tiles.suffix(DominoOptions.handSize))
            }
        } while options.redeals && hands.contains { $0.count(where: \.isDouble) >= 5 }
        stock = tiles
        line = DominoLine()
        events = []
        result = nil
        phase = .play
        roundNumber += 1
        openedByRule = opener == nil
        if let opener {
            turn = opener
            openingTile = nil
        } else {
            // A maior carroça sai; se ninguém tem carroça, a peça mais pesada.
            let all = hands.joined()
            let first = all.filter(\.isDouble).max() ?? all.max()!
            openingTile = first
            turn = hands.firstIndex { $0.contains(first) }!
        }
    }
}
