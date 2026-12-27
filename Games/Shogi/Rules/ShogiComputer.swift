import SearchKit
import SuiteCore

/// Um adversário para o shogi.
///
/// Os níveis mudam quantos lances ele vê à frente, quanto sorteia entre os bons e se procura mates longos.
public struct ShogiComputer: ComputerPlayer {
    public typealias Rules = ShogiRules

    struct Skill {
        var depth: Int
        var nodes = Int.max
        /// Sorteia entre os lances até este tanto piores que o melhor. Um peão vale 90.
        var margin: Int
        /// Chance, em dez, de jogar olhando só a troca seguinte e sorteando largo.
        var slips = 0
        var taste = ShogiTaste()
        /// Posições gastas procurando um mate só com xeques.
        var mateNodes = 0
    }

    var skill: Skill
    var timeLimit: Duration?

    public init(level: ComputerLevel, timeLimit: Duration? = .seconds(3)) {
        skill = switch level {
        case .iniciante: Skill(depth: 1, margin: 160, slips: 5)
        case .casual: Skill(depth: 1, margin: 50, slips: 1)
        case .intermediario: Skill(depth: 2, margin: 25)
        case .forte: Skill(depth: 4, nodes: 60_000, margin: 12, mateNodes: 4000)
        case .mestre: Skill(depth: 20, nodes: 900_000, margin: 0, mateNodes: 60_000)
        }
        self.timeLimit = timeLimit
    }

    public func chooseMove(from state: ShogiState, seat: Seat, random: inout SeededGenerator) throws -> ShogiMove {
        let isSlip = skill.slips > 0 && random.chance(skill.slips, in: 10)
        let margin = isSlip ? 500 : skill.margin
        if skill.mateNodes > 0, let mate = try ShogiMate(limit: skill.mateNodes).find(state.position),
           state.playing(mate).ending?.winner != state.position.side.opposite { return mate }
        let search = AlphaBeta<ShogiNode>(
            limits: SearchLimits(depth: isSlip ? 1 : skill.depth, nodes: skill.nodes, time: timeLimit, tableBits: skill.depth > 4 ? 18 : 15),
            previousKeys: state.history.map(\.key))
        let result = try search.run(from: ShogiNode(state.position, plies: state.moveCount, taste: skill.taste), margin: margin)
        guard let move = result.pick(margin: margin, random: &random) else { throw CancellationError() }
        // Insistir no mesmo xeque perde a partida.
        func loses(_ move: ShogiMove) -> Bool {
            if case .perpetual(let winner) = state.playing(move).ending { winner != state.position.side } else { false }
        }
        if loses(move), let other = result.candidates.first(where: { !loses($0.move) }) { return other.move }
        return move
    }
}

/// Procura um mate em que todo lance do atacante é xeque, do mais curto ao mais longo.
struct ShogiMate {
    let limit: Int

    private final class Count {
        var nodes = 0
        /// Posições em que já se provou não haver mate com tantos lances.
        var failures: [UInt64: Int] = [:]
    }

    func find(_ position: ShogiPosition) throws -> ShogiMove? {
        let count = Count()
        for length in stride(from: 1, through: 15, by: 2) {
            try Task.checkCancellation()
            let before = count.nodes
            if let move = attack(position, length, count) { return move }
            // Nada mudou de tamanho: acabaram os xeques.
            if count.nodes >= limit || length > 1 && count.nodes == before { return nil }
        }
        return nil
    }

    private func attack(_ position: ShogiPosition, _ length: Int, _ count: Count) -> ShogiMove? {
        if let known = count.failures[position.key], known >= length { return nil }
        var moves: [ShogiMove] = []
        position.generate(into: &moves, noisyOnly: false)
        let king = Int(position.kings[1 - position.side.rawValue])
        for move in moves where count.nodes < limit && mayCheck(position, move, king) {
            let next = position.applying(move)
            guard next.isInCheck else { continue }
            count.nodes += 1
            if isMated(next, length - 1, count) { return move }
        }
        if count.nodes < limit { count.failures[position.key] = length }
        return nil
    }

    /// Descarta depressa os lances que não podem dar xeque.
    @inline(__always) private func mayCheck(_ position: ShogiPosition, _ move: ShogiMove, _ king: Int) -> Bool {
        guard move.isDrop else { return true }
        let code = Int(move.source) - 81 | position.side.rawValue << 4
        return position.reach(code, from: Int(move.target), position.occupied).has(king)
    }

    private func isMated(_ position: ShogiPosition, _ length: Int, _ count: Count) -> Bool {
        var moves: [ShogiMove] = []
        position.generate(into: &moves, noisyOnly: false)
        if moves.isEmpty { return true }
        if length <= 0 { return false }
        for move in moves where attack(position.applying(move), length - 1, count) == nil { return false }
        return true
    }
}
