import SuiteCore

/// A partida inteira. As casas são sempre as da estrela vista pelo lugar 0; a tela é que gira para quem olha.
public struct StarState: Codable, Equatable, Sendable {
    public typealias Move = DamasChinesasRules.Move

    public enum Ending: Codable, Equatable, Sendable {
        case won([Int])
        /// Ninguém chegou depois de muitas rodadas, ou ninguém pode mexer.
        case draw
    }

    public struct Trace: Codable, Equatable, Sendable {
        public let seat: Int
        /// Casas pisadas, da saída à chegada.
        public let path: [Int]
        /// Pulou, em vez de dar um passo.
        public let isHop: Bool
    }

    public let options: DamasChinesasRules.Options
    /// As peças de cada lugar, em ordem crescente de casa.
    public private(set) var pieces: [[Int]]
    public private(set) var turn: Int
    /// Jogadas feitas até aqui.
    public private(set) var moveCount = 0
    public private(set) var ending: Ending?
    public private(set) var lastMove: Trace?
    /// De quem é este Mac, na partida contra o computador e em sala.
    public internal(set) var viewer = 0

    /// Rodadas até a partida ser dada como empate.
    public static let roundLimit = 200

    init(options: DamasChinesasRules.Options, starter: Int) {
        self.options = options
        turn = starter
        pieces = (0..<options.players).map { Array(Star.corner(Self.points(options.players)[$0], pieces: options.pieces)) }
    }

    /// Uma posição qualquer. `nil` se as peças não couberem nela.
    public init?(options: DamasChinesasRules.Options, pieces: [[Int]], turn: Int) {
        guard options == options.valid, pieces.count == options.players, pieces.indices.contains(turn),
              pieces.allSatisfy({ $0.count == options.pieces && $0.allSatisfy((0..<Star.count).contains) }),
              Set(pieces.joined()).count == options.pieces * options.players else { return nil }
        self.options = options
        self.pieces = pieces.map { $0.sorted() }
        self.turn = turn
        settle(after: nil)
    }

    // MARK: Lugares

    /// A ponta de cada lugar, no sentido do relógio.
    static func points(_ players: Int) -> [Int] {
        switch players {
        case 2: [0, 3]
        case 3: [0, 2, 4]
        case 4: [0, 1, 3, 4]
        default: [0, 1, 2, 3, 4, 5]
        }
    }

    public var players: Int { options.players }
    public func point(of seat: Int) -> Int { Self.points(players)[seat] }
    public func home(of seat: Int) -> HoleSet { Star.corner(point(of: seat), pieces: options.pieces) }
    public func goal(of seat: Int) -> HoleSet { Star.corner((point(of: seat) + 3) % 6, pieces: options.pieces) }

    /// Quem ganha junto com `seat`, inclusive ele.
    public func team(of seat: Int) -> [Int] {
        options.hasTeams ? [seat, (seat + players / 2) % players].sorted() : [seat]
    }

    public func seat(at hole: Int) -> Int? { pieces.firstIndex { $0.contains(hole) } }
    public var occupied: HoleSet { HoleSet(pieces.joined()) }
    /// Quantas peças já chegaram.
    public func arrived(_ seat: Int) -> Int { (HoleSet(pieces[seat]) & goal(of: seat)).count }

    /// O destino está completo.
    public func isHome(_ seat: Int) -> Bool {
        let goal = goal(of: seat), own = HoleSet(pieces[seat]) & goal
        return own == goal || options.countsBlockedGoal && !own.isEmpty && goal.isSubset(of: occupied)
    }

    // MARK: Jogadas

    /// Onde a peça em `hole` pode terminar a jogada, se for do lugar que tem a vez.
    public func destinations(from hole: Int) -> HoleSet {
        guard ending == nil, pieces[turn].contains(hole) else { return HoleSet() }
        return destinations(from: hole, seat: turn)
    }

    private func destinations(from hole: Int, seat: Int) -> HoleSet {
        var others = occupied
        others.remove(hole)
        let reach = StarTables.shared.reach(from: hole, occupied: others.bits, isLong: options.hasLongHops)
        return HoleSet(bits: reach.steps | reach.hops) & stops(from: hole, seat: seat)
    }

    private func stops(from hole: Int, seat: Int) -> HoleSet {
        let goal = goal(of: seat)
        if !options.canLeaveGoal, goal.contains(hole) { return goal }
        return options.canRestAnywhere ? HoleSet(0..<Star.count) : Star.middle | home(of: seat) | goal
    }

    private func canMove(_ seat: Int) -> Bool { pieces[seat].contains { !destinations(from: $0, seat: seat).isEmpty } }

    public var legalMoves: [Move] {
        guard ending == nil else { return [] }
        return pieces[turn].flatMap { from in destinations(from: from).map { Move(from: from, to: $0) } }
    }

    /// O caminho mais curto até `to`: um passo ou o menor número de pulos.
    public func path(from: Int, to: Int) -> Trace? {
        guard destinations(from: from).contains(to) else { return nil }
        if Star.neighbors[from].contains(to) { return Trace(seat: turn, path: [from, to], isHop: false) }
        var others = occupied
        others.remove(from)
        var previous = [from: from]
        var queue = [from]
        var next = 0
        while next < queue.count, previous[to] == nil {
            let hole = queue[next]
            next += 1
            for direction in 0..<6 {
                let landing = StarTables.shared.hop(from: hole, direction, occupied: others.bits, isLong: options.hasLongHops)
                if landing >= 0, previous[landing] == nil {
                    previous[landing] = hole
                    queue.append(landing)
                }
            }
        }
        var path = [to]
        while let hole = path.last, hole != from {
            guard let before = previous[hole] else { return nil }
            path.append(before)
        }
        return Trace(seat: turn, path: path.reversed(), isHop: true)
    }

    func applying(_ move: Move) -> StarState? {
        guard let trace = path(from: move.from, to: move.to) else { return nil }
        var next = self
        next.pieces[turn].removeAll { $0 == move.from }
        next.pieces[turn].insert(move.to, at: next.pieces[turn].firstIndex { $0 > move.to } ?? next.pieces[turn].count)
        next.moveCount += 1
        next.lastMove = trace
        next.settle(after: turn)
        return next
    }

    /// Vê se alguém ganhou e passa a vez, pulando quem já chegou ou não pode mexer.
    private mutating func settle(after mover: Int?) {
        // Uma peça alheia pode completar o destino de outro lugar; quem mexeu tem a preferência.
        let order = (0..<players).map { ((mover ?? turn) + $0) % players }
        if let winner = order.first(where: { team(of: $0).allSatisfy(isHome) }) {
            ending = .won(team(of: winner))
            return
        }
        guard moveCount < Self.roundLimit * players else { return ending = .draw }
        let candidates = mover.map { mover in (1...players).map { (mover + $0) % players } } ?? order
        if let next = candidates.first(where: { !isHome($0) && canMove($0) }) { turn = next } else { ending = .draw }
    }
}
