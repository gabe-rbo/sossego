import SuiteCore

/// Um adversário para o ludo. Conhece só a mesa: os dados que ainda vão sair não chegam até ele.
public struct LudoComputer: ComputerPlayer {
    public typealias Rules = LudoRules

    struct Skill: Equatable {
        /// Chance, em dez, de mover qualquer peça.
        var slips = 0
        var taste = LudoTaste()
        /// Partidas simuladas por jogada. Zero para decidir só pelo olhar.
        var games = 0
    }

    var skill: Skill
    var timeLimit: Duration?

    public init(level: ComputerLevel, timeLimit: Duration? = .milliseconds(1200)) {
        skill = switch level {
        case .iniciante: Skill(slips: 8, taste: .hasty)
        case .casual: Skill(slips: 3, taste: .hasty)
        case .intermediario: Skill(slips: 1, taste: .hopeful)
        case .forte: Skill()
        case .mestre: Skill(games: 3000)
        }
        self.timeLimit = timeLimit
    }

    public func chooseMove(from state: LudoState, seat: Seat, random: inout SeededGenerator) throws -> LudoRules.Move {
        guard let die = state.die else { return .roll }
        let options = state.movable
        guard let first = options.first else { throw CancellationError() }
        if options.count == 1 { return .advance(first) }
        if skill.slips > 0, random.chance(skill.slips, in: 10) { return .advance(random.element(of: options)!) }
        if skill.games > 0 { return .advance(try simulate(options, die: die, state: state, random: &random)) }
        return .advance(skill.taste.choose(state.board, seat: state.mover, die: die))
    }

    /// Termina a partida muitas vezes depois de cada escolha, sempre com os mesmos dados para todas. Só troca a jogada
    /// que o olhar prefere por outra que vença claramente mais: em poucas partidas, a diferença pode ser só sorte.
    private func simulate(
        _ options: [Int], die: Int, state: LudoState, random: inout SeededGenerator
    ) throws -> Int {
        let deadline = timeLimit.map { ContinuousClock.now + $0 }
        let mover = state.mover
        func start(_ piece: Int) -> (board: LudoBoard, turn: LudoTurn) {
            var board = state.board, turn = state.turn
            let target = board.landing(mover, from: board[mover, piece], die: die)!
            let captured = board.advance(mover, piece, to: target) > 0
            turn.moved(die: die, captured: captured, arrived: target == LudoBoard.goal, on: board)
            return (board, turn)
        }
        let favorite = skill.taste.choose(state.board, seat: mover, die: die)
        let base = start(favorite)
        /// Uma alternativa e as partidas em que só ela, ou só a preferida, venceu.
        struct Rival {
            let piece: Int
            let board: LudoBoard
            let turn: LudoTurn
            var gains = 0, losses = 0
            /// A diferença, em desvios do que a sorte sozinha daria.
            var lead: Double { Double(gains - losses) / Double(max(1, gains + losses)).squareRoot() }
        }
        var rivals = options.filter { $0 != favorite }.map { piece in
            let (board, turn) = start(piece)
            return Rival(piece: piece, board: board, turn: turn)
        }
        for game in 1...skill.games {
            if game.isMultiple(of: 32) {
                try Task.checkCancellation()
                if let deadline, ContinuousClock.now >= deadline { break }
                // Quem já está claramente atrás não merece mais partidas.
                rivals.removeAll { $0.lead < -2 }
                if rivals.isEmpty { break }
            }
            let seed = random.next()
            var luck = SeededGenerator(seed: seed)
            let isWon = LudoTaste.playout(base.board, base.turn, random: &luck, for: mover)
            for index in rivals.indices {
                luck = SeededGenerator(seed: seed)
                let isBetter = LudoTaste.playout(rivals[index].board, rivals[index].turn, random: &luck, for: mover)
                if isBetter, !isWon { rivals[index].gains += 1 }
                if isWon, !isBetter { rivals[index].losses += 1 }
            }
        }
        return rivals.filter { $0.lead > 2 }.max { $0.gains - $0.losses < $1.gains - $1.losses }?.piece ?? favorite
    }
}

/// Um jeito de olhar a mesa. É rápido o bastante para jogar milhares de partidas simuladas por segundo.
struct LudoTaste: Equatable, Sendable {
    /// Quanto vale ter saído da base, em casas.
    var exit = 14
    /// Quanto vale estar a salvo em um abrigo da pista, em centésimos de casa.
    var shelter = 200
    /// Quanto vale estar na reta final, fora do alcance de todos.
    var stretch = 500
    /// Quanto pesa o perigo de ser capturado, em centésimos.
    var fear = 100
    /// Quanto pesa estar atrás de uma peça alheia, pronto para capturar, em centésimos.
    var hunger = 30
    /// Quanto pesa o que os outros têm, em centésimos.
    var rivalry = 60

    /// Só quer andar e capturar.
    static let hasty = LudoTaste(exit: 20, shelter: 0, stretch: 0, fear: 0, hunger: 0, rivalry: 60)
    /// Vê o perigo, mas dá pouco valor a ele.
    static let hopeful = LudoTaste(exit: 14, shelter: 100, stretch: 200, fear: 25, hunger: 0, rivalry: 60)

    /// A melhor das peças que podem andar.
    @inline(__always) func choose(_ board: LudoBoard, seat: Int, die: Int) -> Int {
        var mask = board.movable(seat, die: die)
        var best = mask.trailingZeroBitCount
        // Com uma só, não há o que pensar.
        if mask & (mask &- 1) == 0 { return best }
        var record = Int.min
        while mask != 0 {
            let piece = mask.trailingZeroBitCount
            mask &= mask &- 1
            var next = board
            next.advance(seat, piece, to: board.landing(seat, from: board[seat, piece], die: die)!)
            let score = score(next, seat: seat)
            if score > record { (record, best) = (score, piece) }
        }
        return best
    }

    /// Nota da mesa para `seat`, em centésimos de casa, com a vez já passada aos outros.
    @inline(__always) func score(_ board: LudoBoard, seat: Int) -> Int {
        var own = 0, others = 0
        for player in 0..<board.players {
            let isOwn = board.areAllies(player, seat)
            for piece in 0..<board.pieces {
                let step = board[player, piece]
                guard step > 0 else { continue }
                var value = 100 * (step + exit)
                if step == LudoBoard.goal {
                    value += stretch
                } else if let square = board.square(player, step) {
                    if board.isShelter(square) {
                        value += shelter
                    } else if fear > 0 || hunger > 0 {
                        // Dos meus, conta o perigo; dos outros, a chance de alcançá-los.
                        let weight = isOwn ? fear : player != seat ? hunger : 0
                        if weight > 0 { value -= weight * (step + exit) * risk(board, of: player, on: square, onlyFrom: isOwn ? nil : seat) / 36 }
                    }
                } else {
                    value += stretch * (step - LudoBoard.turnOff) / 6
                }
                if isOwn { own += value } else { others += value }
            }
        }
        return own - others * rivalry / 100
    }

    /// Chance, em trinta e seis avos, de uma peça na casa comum ser alcançada na próxima vez dos outros.
    @inline(__always) private func risk(_ board: LudoBoard, of owner: Int, on square: Int, onlyFrom hunter: Int?) -> Int {
        if board.options.tower != .weak, board.count(of: owner, on: square) >= 2 { return 0 }
        var hits: UInt64 = 0
        var total = 0
        for other in 0..<board.players where !board.areAllies(owner, other) {
            if let hunter, hunter != other { continue }
            for piece in 0..<board.pieces {
                let step = board[other, piece]
                guard step > 0, step < LudoBoard.turnOff else { continue }
                let from = LudoBoard.arm(of: other, players: board.players) * 13 + step - 1
                let distance = ((square - from) % LudoBoard.track + LudoBoard.track) % LudoBoard.track
                guard distance > 0, step + distance <= LudoBoard.turnOff else { continue }
                // Dois caçadores à mesma distância não dobram a chance se forem da mesma cor.
                let bit: UInt64 = 1 << UInt64(other * 13 + min(distance, 13) - 1)
                guard distance <= 12, hits & bit == 0 else { continue }
                hits |= bit
                total += distance <= 6 ? 6 : 1
            }
        }
        return min(total, 30)
    }

    /// Joga até o fim com este olhar para todos. Verdadeiro se o lado de `seat` venceu.
    @inline(never) static func playout(_ board: LudoBoard, _ turn: LudoTurn, random: inout SeededGenerator, for seat: Int) -> Bool {
        let taste = LudoTaste()
        var board = board, turn = turn
        if board.hasWon(seat) { return true }
        for _ in 0..<4000 {
            let die = random.int(below: 6) + 1
            let mover = board.mover(for: turn.seat)
            guard turn.rolled(die, on: board) != 0 else { continue }
            let piece = taste.choose(board, seat: mover, die: die)
            let target = board.landing(mover, from: board[mover, piece], die: die)!
            let captured = board.advance(mover, piece, to: target) > 0
            if target == LudoBoard.goal, board.hasWon(mover) { return board.areAllies(mover, seat) }
            turn.moved(die: die, captured: captured, arrived: target == LudoBoard.goal, on: board)
        }
        return false
    }
}
