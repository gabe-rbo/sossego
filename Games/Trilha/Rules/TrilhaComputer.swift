import SearchKit
import SuiteCore

/// O que cada nível muda na trilha.
struct TrilhaSkill {
    /// Jogadas que enxerga à frente. Capturas são seguidas até acalmar.
    var depth: Int
    var nodes: Int
    /// Quanto a jogada escolhida pode ser pior que a melhor, em pontos da avaliação. Uma peça vale 100.
    var margin: Int
    /// De cada dez vezes, quantas joga sem reparar em nada.
    var blunders = 0

    static func of(_ level: ComputerLevel) -> TrilhaSkill {
        switch level {
        case .iniciante: TrilhaSkill(depth: 1, nodes: .max, margin: 60, blunders: 3)
        case .casual: TrilhaSkill(depth: 1, nodes: .max, margin: 22)
        case .intermediario: TrilhaSkill(depth: 3, nodes: .max, margin: 8)
        case .forte: TrilhaSkill(depth: 6, nodes: 200_000, margin: 0)
        case .mestre: TrilhaSkill(depth: 40, nodes: 3_000_000, margin: 0)
        }
    }
}

/// Adversário da trilha: busca alfa-beta numa thread só.
public struct TrilhaComputer: ComputerPlayer {
    public typealias Rules = TrilhaRules

    public struct NoLegalMove: Error {}

    /// Trava de segurança para um Mac ocupado. O que define o nível é o esforço da busca.
    static let timeLimit: Duration = .milliseconds(2500)

    public let level: ComputerLevel
    var skill: TrilhaSkill
    /// `nil` deixa a busca reproduzível.
    let timeLimit: Duration?

    public init(level: ComputerLevel) { self.init(level: level, timeLimit: Self.timeLimit) }

    init(level: ComputerLevel, timeLimit: Duration?) {
        self.level = level
        self.timeLimit = timeLimit
        skill = .of(level)
    }

    public func chooseMove(
        from observation: TrilhaObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> TrilhaMove {
        let position = observation.position
        if skill.blunders > 0, random.chance(skill.blunders, in: 10),
           let move = random.element(of: position.legalMoves) { return move }
        // As primeiras peças variam um pouco, para as partidas não se repetirem.
        let isOpening = position.total(.white) + position.total(.black) == 2 * position.rules.pieces
            && position.onBoard(.white) + position.onBoard(.black) < 4
        let margin = max(skill.margin, isOpening ? 12 : 0)
        let limits = SearchLimits(
            depth: skill.depth, nodes: skill.nodes, time: timeLimit, tableBits: level >= .forte ? 19 : 12)
        let result = try AlphaBeta<TrilhaPosition>(limits: limits, previousKeys: observation.previousKeys)
            .run(from: position, margin: margin)
        guard let move = result.pick(margin: margin, random: &random) else { throw NoLegalMove() }
        return move
    }
}
