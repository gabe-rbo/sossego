import SearchKit

/// As peças de até seis lugares, sem vetores.
struct SixSets {
    private var a: UInt128 = 0, b: UInt128 = 0, c: UInt128 = 0, d: UInt128 = 0, e: UInt128 = 0, f: UInt128 = 0

    subscript(seat: Int) -> UInt128 {
        @inline(__always) get {
            switch seat {
            case 0: a
            case 1: b
            case 2: c
            case 3: d
            case 4: e
            default: f
            }
        }
        @inline(__always) set {
            switch seat {
            case 0: a = newValue
            case 1: b = newValue
            case 2: c = newValue
            case 3: d = newValue
            case 4: e = newValue
            default: f = newValue
            }
        }
    }
}

/// Como avaliar uma peça pela linha em que está.
struct StarTaste: Sendable {
    /// Quanto pesa cada linha que falta, ao quadrado: evita deixar peças para trás.
    var lag = 6
    /// Quanto pesa cada meia casa fora do eixo.
    var drift = 4
    /// Quanto vale atrasar o adversário que está mais perto de ganhar, em centésimos do próprio avanço.
    var rivalry = 100

    static let standard = StarTaste()
}

/// O que não muda durante a busca. Vive enquanto a busca durar.
final class StarBoard: @unchecked Sendable {
    let players: Int
    let me: Int
    let isLong: Bool
    let canLeaveGoal: Bool
    let countsBlockedGoal: Bool
    let rivalry: Int
    /// Bits dos lugares do meu lado.
    let mine: [Bool]
    let goals: [UInt128]
    let stops: [UInt128]
    let point: [Int]
    /// Valor de cada casa para cada lugar.
    let worth: UnsafeMutablePointer<Int32>

    init(_ state: StarState, me: Int, taste: StarTaste) {
        let options = state.options
        players = options.players
        self.me = me
        isLong = options.hasLongHops
        canLeaveGoal = options.canLeaveGoal
        countsBlockedGoal = options.countsBlockedGoal
        rivalry = taste.rivalry
        let team = state.team(of: me)
        mine = (0..<players).map(team.contains)
        goals = (0..<players).map { state.goal(of: $0).bits }
        point = (0..<players).map { state.point(of: $0) }
        stops = (0..<players).map { seat in
            options.canRestAnywhere ? HoleSet(0..<Star.count).bits
                : (Star.middle | state.home(of: seat) | state.goal(of: seat)).bits
        }
        worth = .allocate(capacity: players * Star.count)
        for seat in 0..<players {
            for hole in 0..<Star.count {
                let rank = Star.ranks[point[seat]][hole], left = 16 - rank
                worth[seat * Star.count + hole] = Int32(100 * rank - taste.lag * left * left / 4
                    - (rank < 13 ? taste.drift * Star.drifts[point[seat]][hole] : 0))
            }
        }
    }

    deinit { worth.deallocate() }
}

/// A posição como o computador a vê: ele joga, e depois responde só o rival com a resposta que mais o prejudica.
///
/// Com dois jogadores é a busca alfa-beta de sempre. Com mais, é a "melhor resposta" (best-reply search), que deixa
/// ver mais jogadas à frente do que esperar a vez de cada um.
struct StarNode: SearchPosition {
    struct Move: Equatable {
        let seat: Int8, from: Int8, to: Int8
        /// Linhas que a peça avança.
        let gain: Int8
    }

    private unowned(unsafe) let board: StarBoard
    private(set) var sets = SixSets()
    private(set) var occupied: UInt128 = 0
    private var totals = SIMD8<Int32>()
    private(set) var key: UInt64
    private var isMine: Bool
    /// 1 se o meu lado chegou, -1 se um rival chegou.
    private var winner = 0
    /// Só o meu lado joga: os outros já não atrapalham.
    var isAlone = false

    init(_ state: StarState, board: StarBoard) {
        self.board = board
        key = 0x51AB
        isMine = true
        for seat in 0..<state.players {
            sets[seat] = HoleSet(state.pieces[seat]).bits
            occupied |= sets[seat]
            for hole in state.pieces[seat] {
                key ^= StarTables.shared.keys[seat * Star.count + hole]
                totals[seat] += board.worth[seat * Star.count + hole]
            }
        }
    }

    var reversiblePlies: Int { 0 }
    var isDrawnByCount: Bool { false }
    var mustPlayNoisy: Bool { false }
    var scoreWithoutMoves: Int { winner == 0 ? 0 : (winner > 0) == isMine ? SearchScore.win : -SearchScore.win }

    var evaluation: Int { isMine ? standing : -standing }

    /// A nota para o meu lado, seja de quem for a vez.
    private var standing: Int {
        if winner != 0 { return winner > 0 ? SearchScore.win - 1 : 1 - SearchScore.win }
        var own = 0, best = Int32.min
        for seat in 0..<board.players {
            if board.mine[seat] { own += Int(totals[seat]) } else { best = max(best, rivalTotal(seat)) }
        }
        return max(-14_000, min(14_000, (own - Int(best) * board.rivalry / 100) / 2))
    }

    /// O total de um rival, somado ao do parceiro dele quando há duplas.
    @inline(__always) private func rivalTotal(_ seat: Int) -> Int32 {
        board.hasTeams ? totals[seat] + totals[(seat + board.players / 2) % board.players] : totals[seat]
    }

    // MARK: Jogadas

    func generateMoves(into moves: inout [Move], noisyOnly: Bool) {
        guard !noisyOnly, winner == 0 else { return }
        generate(into: &moves, lowest: 0)
        if moves.isEmpty { generate(into: &moves, lowest: -16) }
        // As que mais avançam primeiro. A ordem entre iguais é a de geração.
        moves.sort { ($0.gain, $1.from, $1.to) > ($1.gain, $0.from, $0.to) }
    }

    /// - Parameter lowest: o menor avanço aceito. Voltar quase nunca ajuda e multiplica as jogadas.
    func generate(into moves: inout [Move], lowest: Int) {
        if isMine { return generate(for: board.me, into: &moves, lowest: lowest) }
        for seat in 0..<board.players where !board.mine[seat] { generate(for: seat, into: &moves, lowest: lowest) }
    }

    private func generate(for seat: Int, into moves: inout [Move], lowest: Int) {
        let tables = StarTables.shared
        let ranks = tables.ranks + board.point[seat] * Star.count
        let goal = board.goals[seat]
        var rest = sets[seat]
        while rest != 0 {
            let from = rest.trailingZeroBitCount
            rest &= rest &- 1
            let bit: UInt128 = 1 << UInt128(from)
            let reach = tables.reach(from: from, occupied: occupied & ~bit, isLong: board.isLong)
            var targets = (reach.steps | reach.hops) & (!board.canLeaveGoal && goal & bit != 0 ? goal : board.stops[seat])
            while targets != 0 {
                let to = targets.trailingZeroBitCount
                targets &= targets &- 1
                let gain = Int(ranks[to]) - Int(ranks[from])
                if gain >= lowest {
                    moves.append(Move(seat: Int8(seat), from: Int8(from), to: Int8(to), gain: Int8(gain)))
                }
            }
        }
    }

    func applying(_ move: Move) -> StarNode {
        var next = self
        let seat = Int(move.seat), from = Int(move.from), to = Int(move.to), base = seat * Star.count
        let change: UInt128 = 1 << UInt128(from) | 1 << UInt128(to)
        next.sets[seat] ^= change
        next.occupied ^= change
        next.totals[seat] += board.worth[base + to] - board.worth[base + from]
        next.key ^= StarTables.shared.keys[base + from] ^ StarTables.shared.keys[base + to]
        if next.isDone(seat) {
            // Em dupla, só acaba quando os dois chegam.
            if !board.hasTeams || next.isDone((seat + board.players / 2) % board.players) {
                next.winner = board.mine[seat] ? 1 : -1
            }
        }
        if !isAlone {
            next.isMine.toggle()
            next.key ^= 0x9E37_79B9_7F4A_7C15
        }
        return next
    }

    private func isDone(_ seat: Int) -> Bool {
        let goal = board.goals[seat], own = sets[seat] & goal
        return own == goal || board.countsBlockedGoal && own != 0 && goal & ~occupied == 0
    }

    var isWon: Bool { winner > 0 }
    var occupiedByMe: UInt128 { sets[board.me] }

    func isQuiet(_ move: Move) -> Bool { true }
    func historyIndex(_ move: Move) -> Int { (Int(move.seat) * Star.count + Int(move.from)) * Star.count + Int(move.to) }
    static var historySize: Int { Star.points * Star.count * Star.count }

    // MARK: Fim da corrida

    /// Nenhum rival ainda pode atrapalhar nem ajudar: todos já passaram das minhas peças de trás.
    var isRace: Bool {
        let ranks = StarTables.shared.ranks + board.point[board.me] * Star.count
        var lowest = 16
        for hole in HoleSet(bits: sets[board.me]) { lowest = min(lowest, Int(ranks[hole])) }
        let field = Star.middle.bits | board.goals[board.me]
        for seat in 0..<board.players where seat != board.me {
            for hole in HoleSet(bits: sets[seat] & field) where Int(ranks[hole]) >= lowest - 1 { return false }
        }
        return true
    }
}

extension StarBoard {
    var hasTeams: Bool { mine.count { $0 } == 2 }
}
