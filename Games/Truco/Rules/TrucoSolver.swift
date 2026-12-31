/// Resolve o resto de uma mão com todas as cartas abertas, só pela força delas e sem apostas.
///
/// O computador sorteia muitas distribuições possíveis e resolve cada uma: a média é a chance de ganhar.
struct TrucoSolver {
    /// Uma posição compacta. Cada mão usa três campos de cinco bits com `força + 1`; zero é vazio.
    struct Position {
        var hands: UInt64 = 0
        var turn = 0
        var opener = 0
        var played = 0
        /// Maior carta da vaza, os lados que a têm e o primeiro e o último lugar a jogá-la.
        var top = -2
        var topTeams = 0
        var firstBest = 0
        var lastBest = 0
        /// Donos das vazas completas: 0, 1 ou 2 no empate.
        var firstTrick = -1
        var secondTrick = -1

        func strength(seat: Int, slot: Int) -> Int { Int(hands >> UInt64(seat * 15 + slot * 5) & 31) - 1 }

        mutating func setHand(_ seat: Int, _ strengths: [Int]) {
            for (slot, strength) in strengths.enumerated() {
                hands |= UInt64(strength + 1) << UInt64(seat * 15 + slot * 5)
            }
        }

        mutating func removeCard(seat: Int, slot: Int) { hands &= ~(31 << UInt64(seat * 15 + slot * 5)) }
    }

    let seatCount: Int
    let tieLead: TrucoOptions.TieLead
    /// Resultado das três vazas empatadas para o lado 0: 1, 0 ou -1.
    let allTied: Int

    init(options: TrucoOptions, starter: Int) {
        seatCount = options.seatCount
        tieLead = options.tieLead
        allTied = options.allTied == .nobody ? 0 : starter % 2 == 0 ? 1 : -1
    }

    /// 1 se o lado 0 ganha, -1 se perde e 0 se a mão empata.
    func value(_ position: Position, alpha: Int = -1, beta: Int = 1) -> Int {
        var (alpha, beta) = (alpha, beta)
        let isMaximizing = position.turn % 2 == 0
        var best = isMaximizing ? -1 : 1
        var tried = 0
        for slot in 0..<3 {
            let strength = position.strength(seat: position.turn, slot: slot)
            guard strength >= 0, tried >> strength & 1 == 0 else { continue }
            tried |= 1 << strength
            let score = after(position, slot: slot, strength: strength, alpha: alpha, beta: beta)
            if isMaximizing {
                best = max(best, score)
                alpha = max(alpha, best)
            } else {
                best = min(best, score)
                beta = min(beta, best)
            }
            if alpha >= beta { break }
        }
        return best
    }

    /// O valor depois de jogar a carta de um lugar da mão. Coberta, `strength` é -1.
    func after(_ start: Position, slot: Int, strength: Int, alpha: Int = -1, beta: Int = 1) -> Int {
        var position = start
        position.removeCard(seat: start.turn, slot: slot)
        Self.add(strength, seat: start.turn, to: &position)
        guard position.played == seatCount else {
            position.turn = (position.turn + 1) % seatCount
            return value(position, alpha: alpha, beta: beta)
        }
        let owner = position.topTeams == 3 ? 2 : position.topTeams - 1
        if let result = decided(position, owner) { return result }
        if position.firstTrick < 0 { position.firstTrick = owner } else { position.secondTrick = owner }
        position.opener = switch tieLead {
        case _ where owner < 2: position.firstBest
        case .opener: position.opener
        case .firstTier: position.firstBest
        case .tier: position.lastBest
        }
        position.turn = position.opener
        (position.played, position.top, position.topTeams) = (0, -2, 0)
        return value(position, alpha: alpha, beta: beta)
    }

    static func add(_ strength: Int, seat: Int, to position: inout Position) {
        let team = 1 << (seat % 2)
        if strength > position.top {
            (position.top, position.topTeams) = (strength, team)
            (position.firstBest, position.lastBest) = (seat, seat)
        } else if strength == position.top {
            position.topTeams |= team
            position.lastBest = seat
        }
        position.played += 1
    }

    private func decided(_ position: Position, _ owner: Int) -> Int? {
        func points(_ team: Int) -> Int { team == 0 ? 1 : -1 }
        if position.firstTrick < 0 { return nil }
        if position.firstTrick == 2 {
            if owner != 2 { return points(owner) }
            return position.secondTrick == 2 ? allTied : nil
        }
        if owner == 2 || owner == position.firstTrick { return points(position.firstTrick) }
        // Uma para cada lado: a terceira decide.
        return position.secondTrick >= 0 ? points(owner) : nil
    }
}
