import SearchKit
import SuiteCore

/// A posição para a busca, que troca de lado a cada lance. Quando alguém ganha outra jogada, o adversário aparece no meio
/// com uma única resposta: passar.
struct MancalaNode: SearchPosition {
    typealias Move = Int8

    static let pass: Int8 = -1

    let position: MancalaPosition
    var mustPass = false

    /// De quem é a vez na busca.
    @inline(__always) private var side: MancalaSide { mustPass ? position.sideToMove.opposite : position.sideToMove }

    var key: UInt64 {
        let halves = unsafeBitCast(position.pits, to: SIMD2<UInt64>.self)
        return mixKey(mixKey(UInt64(position.sideToMove.rawValue) << 1 | (mustPass ? 1 : 0), halves[0]), halves[1])
    }
    var reversiblePlies: Int { 0 }
    var isDrawnByCount: Bool { false }
    var mustPlayNoisy: Bool { mustPass }

    func generateMoves(into moves: inout [Int8], noisyOnly: Bool) {
        if position.isOver { return }
        if mustPass { return moves.append(Self.pass) }
        let own = position.sideToMove
        // Jogadas que dão outra vez vêm primeiro, da casa mais perto do armazém para a mais longe.
        for repeats in [true, false] {
            if !repeats, noisyOnly { return }
            for house in own.houses.reversed() where position.pits[house] != 0 {
                let landsInStore = position.rules.givesExtraTurn && (house + position[house] - own.store) % 13 == 0
                if landsInStore == repeats { moves.append(Int8(house)) }
            }
        }
    }

    func applying(_ move: Int8) -> MancalaNode {
        if move == Self.pass { return MancalaNode(position: position) }
        let next = position.playing(Int(move))
        return MancalaNode(position: next, mustPass: !next.isOver && next.sideToMove == position.sideToMove)
    }

    func isQuiet(_ move: Int8) -> Bool { true }
    static var historySize: Int { 15 }
    func historyIndex(_ move: Int8) -> Int { Int(move) + 1 }

    @inline(__always) private var lead: Int { position.store(of: side) - position.store(of: side.opposite) }

    /// Ganhar por mais sementes vale mais.
    var scoreWithoutMoves: Int { lead == 0 ? 0 : lead * 50 + (lead > 0 ? 20_000 : -20_000) }

    var evaluation: Int {
        if position.isOver { return lead == 0 ? 0 : (lead > 0 ? 1 : -1) * (SearchScore.decisive - 200 + abs(lead)) }
        var loose = 0
        for house in side.houses { loose += position[house] }
        for house in side.opposite.houses { loose -= position[house] }
        // As sementes soltas do próprio lado costumam ficar com o dono.
        return 10 * lead + (position.rules.sweep == .owner ? 3 : 1) * loose + (mustPass ? -6 : 6)
    }
}

/// O que cada nível muda na mancala.
struct MancalaSkill {
    /// Jogadas que enxerga à frente.
    var depth: Int
    var nodes: Int
    /// Quanto a jogada escolhida pode ser pior que a melhor. Uma semente no armazém vale 10.
    var margin: Int
    /// De cada dez vezes, quantas joga sem reparar em nada.
    var blunders = 0

    static func of(_ level: ComputerLevel) -> MancalaSkill {
        switch level {
        case .iniciante: MancalaSkill(depth: 1, nodes: .max, margin: 40, blunders: 5)
        case .casual: MancalaSkill(depth: 1, nodes: .max, margin: 25)
        case .intermediario: MancalaSkill(depth: 3, nodes: .max, margin: 12)
        case .forte: MancalaSkill(depth: 7, nodes: 150_000, margin: 0)
        case .mestre: MancalaSkill(depth: 48, nodes: 4_000_000, margin: 0)
        }
    }
}

/// Adversário da mancala: busca alfa-beta numa thread só.
public struct MancalaComputer: ComputerPlayer {
    public typealias Rules = MancalaRules

    public struct NoLegalMove: Error {}

    /// Trava de segurança para um Mac ocupado. O que define o nível é o esforço da busca.
    static let timeLimit: Duration = .milliseconds(2500)

    public let level: ComputerLevel
    var skill: MancalaSkill
    /// `nil` deixa a busca reproduzível.
    let timeLimit: Duration?

    public init(level: ComputerLevel) { self.init(level: level, timeLimit: Self.timeLimit) }

    init(level: ComputerLevel, timeLimit: Duration?) {
        self.level = level
        self.timeLimit = timeLimit
        skill = .of(level)
    }

    public func chooseMove(from position: MancalaPosition, seat: Seat, random: inout SeededGenerator) throws -> Int {
        let legal = position.legalHouses
        guard !legal.isEmpty else { throw NoLegalMove() }
        if skill.blunders > 0, random.chance(skill.blunders, in: 10) { return random.element(of: legal)! }
        let limits = SearchLimits(
            depth: skill.depth, nodes: skill.nodes, time: timeLimit, tableBits: level >= .forte ? 19 : 12)
        // Na primeira jogada varia um pouco, para as partidas não se repetirem.
        let isFirst = position.store(of: .south) + position.store(of: .north) == 0
        let margin = max(skill.margin, isFirst ? 8 : 0)
        let result = try AlphaBeta<MancalaNode>(limits: limits).run(from: MancalaNode(position: position), margin: margin)
        guard let move = result.pick(margin: margin, random: &random) else { throw NoLegalMove() }
        return Int(move)
    }
}
