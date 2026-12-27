import SearchKit
import SuiteCore

/// O que cada nível muda no reversi.
struct ReversiSkill {
    /// Jogadas que enxerga à frente.
    var depth: Int
    var nodes: Int
    /// Com até tantas casas vazias, calcula a partida até o fim.
    var endgame: Int
    /// Quanto a jogada escolhida pode ser pior que a melhor, em pontos da avaliação.
    var margin: Int
    /// Conta só as peças que vira, como quem está aprendendo.
    var isGreedy = false

    static func of(_ level: ComputerLevel) -> ReversiSkill {
        switch level {
        case .iniciante: ReversiSkill(depth: 1, nodes: .max, endgame: 0, margin: 3, isGreedy: true)
        case .casual: ReversiSkill(depth: 1, nodes: .max, endgame: 2, margin: 25)
        case .intermediario: ReversiSkill(depth: 3, nodes: .max, endgame: 8, margin: 10)
        case .forte: ReversiSkill(depth: 6, nodes: 400_000, endgame: 12, margin: 0)
        case .mestre: ReversiSkill(depth: 30, nodes: 2_500_000, endgame: 17, margin: 0)
        }
    }
}

/// Adversário do reversi: busca alfa-beta numa thread só, exata nas últimas casas.
public struct ReversiComputer: ComputerPlayer {
    public typealias Rules = ReversiRules

    public struct NoLegalMove: Error {}

    /// Trava de segurança para um Mac ocupado. O que define o nível é o esforço da busca.
    static let timeLimit: Duration = .milliseconds(2500)

    public let level: ComputerLevel
    var skill: ReversiSkill
    /// `nil` deixa a busca reproduzível.
    let timeLimit: Duration?

    public init(level: ComputerLevel) { self.init(level: level, timeLimit: Self.timeLimit) }

    init(level: ComputerLevel, timeLimit: Duration?) {
        self.level = level
        self.timeLimit = timeLimit
        skill = .of(level)
    }

    public func chooseMove(
        from position: ReversiPosition, seat: Seat, random: inout SeededGenerator
    ) throws -> GridPoint {
        let points = position.legalPoints
        guard !points.isEmpty else { throw NoLegalMove() }
        // As primeiras jogadas se equivalem por simetria.
        let discs = position.count(of: .black) + position.count(of: .white)
        if position.isPlacingFree || discs == 4 { return random.element(of: points)! }
        if skill.isGreedy { return greedyMove(position, points, random: &random) }

        let vacant = position.empty.nonzeroBitCount
        let isEnding = vacant <= skill.endgame
        // As duas ou três jogadas seguintes variam um pouco, para as partidas não se repetirem.
        let margin = isEnding ? 0 : max(skill.margin, discs <= 8 ? 4 : 0)
        let limits = SearchLimits(
            depth: isEnding ? vacant + 2 : skill.depth, nodes: skill.nodes, time: timeLimit,
            tableBits: level >= .forte ? 19 : 12)
        let result = try AlphaBeta<ReversiPosition>(limits: limits).run(from: position, margin: margin)
        guard let move = result.pick(margin: margin, random: &random), move != 0 else { throw NoLegalMove() }
        let index = move.trailingZeroBitCount
        return GridPoint(index / 8, index % 8)
    }

    private func greedyMove(
        _ position: ReversiPosition, _ points: [GridPoint], random: inout SeededGenerator
    ) -> GridPoint {
        let gains = points.map { point in
            ReversiPosition.flips(ReversiPosition.bit(point.row, point.column), position.own, position.enemy).nonzeroBitCount
                * (position.fewestWins ? -1 : 1)
        }
        let best = gains.max()!
        return random.element(of: zip(points, gains).filter { $0.1 > best - skill.margin }.map(\.0))!
    }
}
