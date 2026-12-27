import SearchKit
import SuiteCore

/// O que cada nível muda nas damas.
struct DamasSkill {
    /// Meios-lances que enxerga antes de seguir as capturas até o fim.
    var depth: Int
    var nodes: Int
    /// Quanto o lance escolhido pode ser pior que o melhor, em centésimos de pedra.
    var margin: Int
    /// A mesma folga nos primeiros lances, para as partidas não se repetirem.
    var openingMargin: Int

    static func of(_ level: ComputerLevel) -> DamasSkill {
        switch level {
        case .iniciante: DamasSkill(depth: 1, nodes: .max, margin: 60, openingMargin: 60)
        case .casual: DamasSkill(depth: 2, nodes: .max, margin: 25, openingMargin: 25)
        case .intermediario: DamasSkill(depth: 4, nodes: .max, margin: 10, openingMargin: 15)
        case .forte: DamasSkill(depth: 7, nodes: 200_000, margin: 0, openingMargin: 10)
        case .mestre: DamasSkill(depth: 40, nodes: 2_500_000, margin: 0, openingMargin: 6)
        }
    }
}

/// Adversário das damas: busca alfa-beta numa thread só, sem guardar nada entre os lances.
public struct DamasComputer: ComputerPlayer {
    public typealias Rules = DamasRules

    public struct NoLegalMove: Error {}

    /// Trava de segurança para um Mac ocupado. O que define o nível é o esforço da busca.
    static let timeLimit: Duration = .milliseconds(2500)

    public let level: ComputerLevel
    var skill: DamasSkill
    /// `nil` deixa a busca reproduzível.
    let timeLimit: Duration?

    public init(level: ComputerLevel) { self.init(level: level, timeLimit: Self.timeLimit) }

    init(level: ComputerLevel, timeLimit: Duration?) {
        self.level = level
        self.timeLimit = timeLimit
        skill = .of(level)
    }

    public func chooseMove(
        from observation: DamasObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> DamasMove {
        let position = observation.position
        let pieces = position.count(of: .white) + position.count(of: .black)
        let isOpening = pieces >= position.rules.startingRows * Int(position.rules.side) - 2
        let margin = isOpening ? skill.openingMargin : skill.margin
        let limits = SearchLimits(
            depth: skill.depth, nodes: skill.nodes, time: timeLimit, tableBits: level >= .forte ? 19 : 12)
        let result = try AlphaBeta<DamasPosition>(limits: limits, previousKeys: observation.previousKeys)
            .run(from: position, margin: margin)
        guard let move = result.pick(margin: margin, random: &random) else { throw NoLegalMove() }
        return move
    }
}
