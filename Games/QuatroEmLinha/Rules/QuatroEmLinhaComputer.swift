import SearchKit
import SuiteCore

/// O que cada nível muda no quatro em linha.
struct FourSkill {
    /// Jogadas que enxerga à frente. Ameaças imediatas são seguidas até o fim mesmo depois disso.
    var depth: Int
    var nodes: Int
    /// Quanto a jogada escolhida pode ser pior que a melhor, em pontos da avaliação.
    var margin: Int
    /// De cada dez vezes, quantas nem repara em uma linha pronta para fechar.
    var blunders = 0

    static func of(_ level: ComputerLevel) -> FourSkill {
        switch level {
        case .iniciante: FourSkill(depth: 1, nodes: .max, margin: 40, blunders: 4)
        case .casual: FourSkill(depth: 1, nodes: .max, margin: 14)
        case .intermediario: FourSkill(depth: 4, nodes: .max, margin: 5)
        case .forte: FourSkill(depth: 9, nodes: 150_000, margin: 0)
        case .mestre: FourSkill(depth: 42, nodes: 3_000_000, margin: 0)
        }
    }
}

/// Adversário do quatro em linha: busca alfa-beta numa thread só.
public struct QuatroEmLinhaComputer: ComputerPlayer {
    public typealias Rules = QuatroEmLinhaRules

    public struct NoLegalMove: Error {}

    /// Trava de segurança para um Mac ocupado. O que define o nível é o esforço da busca.
    static let timeLimit: Duration = .milliseconds(2500)

    public let level: ComputerLevel
    var skill: FourSkill
    /// `nil` deixa a busca reproduzível.
    let timeLimit: Duration?

    public init(level: ComputerLevel) { self.init(level: level, timeLimit: Self.timeLimit) }

    init(level: ComputerLevel, timeLimit: Duration?) {
        self.level = level
        self.timeLimit = timeLimit
        skill = .of(level)
    }

    public func chooseMove(
        from observation: FourObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> FourMove {
        let position = observation.position
        let legal = position.legalMoves
        guard !legal.isEmpty else { throw NoLegalMove() }
        if skill.blunders > 0, random.chance(skill.blunders, in: 10) { return random.element(of: legal)! }
        // As primeiras jogadas variam um pouco, para as partidas não se repetirem.
        let margin = max(skill.margin, position.plies < 2 ? 6 : 0)
        let limits = SearchLimits(
            depth: skill.depth, nodes: skill.nodes, time: timeLimit, tableBits: level >= .forte ? 19 : 12)
        let result = try AlphaBeta<FourPosition>(limits: limits, previousKeys: observation.previousKeys)
            .run(from: position, margin: margin)
        guard let move = result.pick(margin: margin, random: &random) else { throw NoLegalMove() }
        return move
    }
}
