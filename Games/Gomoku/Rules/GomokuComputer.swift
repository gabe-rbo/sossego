import SearchKit
import SuiteCore

/// O que cada nível muda no gomoku.
struct GomokuSkill {
    /// Jogadas que enxerga à frente.
    var depth: Int
    var nodes: Int
    /// Quanto a jogada escolhida pode ser pior que a melhor, em pontos da avaliação.
    var margin: Int
    /// De cada dez vezes, quantas só pensa no próprio ataque e não repara no que o adversário prepara.
    var oversights = 0
    /// Também deixa de ver uma quatro que o adversário vai completar.
    var missesFours = false
    /// Calcula sequências de quatros até o fim.
    var followsFours = true

    static func of(_ level: ComputerLevel) -> GomokuSkill {
        switch level {
        case .iniciante:
            GomokuSkill(depth: 1, nodes: .max, margin: 40, oversights: 5, missesFours: true, followsFours: false)
        case .casual: GomokuSkill(depth: 1, nodes: .max, margin: 16, oversights: 2, followsFours: false)
        case .intermediario: GomokuSkill(depth: 2, nodes: .max, margin: 5, followsFours: false)
        case .forte: GomokuSkill(depth: 5, nodes: 20_000, margin: 0)
        case .mestre: GomokuSkill(depth: 40, nodes: 450_000, margin: 0)
        }
    }
}

/// Adversário do gomoku: busca alfa-beta numa thread só.
public struct GomokuComputer: ComputerPlayer {
    public typealias Rules = GomokuRules

    public struct NoLegalMove: Error {}

    /// Trava de segurança para um Mac ocupado. O que define o nível é o esforço da busca.
    static let timeLimit: Duration = .milliseconds(2500)

    public let level: ComputerLevel
    var skill: GomokuSkill
    /// `nil` deixa a busca reproduzível.
    let timeLimit: Duration?

    public init(level: ComputerLevel) { self.init(level: level, timeLimit: Self.timeLimit) }

    init(level: ComputerLevel, timeLimit: Duration?) {
        self.level = level
        self.timeLimit = timeLimit
        skill = .of(level)
    }

    public func chooseMove(from state: GomokuState, seat: Seat, random: inout SeededGenerator) throws -> GomokuMove {
        guard state.ending == nil else { throw NoLegalMove() }
        switch state.phase {
        case .playing:
            return .place(try choosePoint(state, &random))
        case .placing:
            return .place(try balancedPoint(state, &random))
        case .choosing(let canExtend):
            if level == .iniciante { return .take(random.chance(1, in: 2) ? .white : .black) }
            // A próxima pedra é sempre branca.
            let score = try value(node(state.board, .white, state), share: 1)
            if canExtend, level >= .forte, abs(score) < 60, random.chance(1, in: 3) { return .extend }
            return .take(score >= 0 ? .white : .black)
        }
    }

    // MARK: Jogar

    private func choosePoint(_ state: GomokuState, _ random: inout SeededGenerator) throws -> GridPoint {
        if state.board.count == 0 { return GomokuBoard.center }
        if state.opening == .pro, state.board.count == 2 { return try distantPoint(state, &random) }
        let root = node(state.board, state.colorToMove, state)
        if skill.oversights > 0, !root.isForced || skill.missesFours, random.chance(skill.oversights, in: 10) {
            return attackingPoint(root, state, &random)
        }
        // As primeiras jogadas variam um pouco, para as partidas não se repetirem.
        let margin = max(skill.margin, state.board.count < 6 ? 10 : 0)
        let result = try AlphaBeta<GomokuNode>(limits: limits(share: 1)).run(from: root, margin: margin)
        guard let move = result.pick(margin: margin, random: &random) else { throw NoLegalMove() }
        return Self.point(move)
    }

    /// Continua o próprio ataque sem olhar o do adversário.
    private func attackingPoint(_ root: GomokuNode, _ state: GomokuState, _ random: inout SeededGenerator) -> GridPoint {
        let points = nearbyPoints(state.board, reach: 2).map { point in
            (point: point, score: root.ranks(at: point).reduce(0) { $0 + 1 << Int($1) } + random.int(below: 6))
        }
        return points.max { $0.score < $1.score }!.point
    }

    /// A segunda preta da abertura afastada, entre as casas logo depois da área proibida.
    private func distantPoint(_ state: GomokuState, _ random: inout SeededGenerator) throws -> GridPoint {
        let center = GomokuBoard.center
        let points = GomokuBoard.size.points.filter {
            max(abs($0.row - center.row), abs($0.column - center.column)) == 3 && state.canPlace(at: $0)
        }
        return try pick(points, state, &random) { $0 }
    }

    // MARK: Abertura com troca

    /// Uma pedra que deixe os dois lados parecidos, para tanto fazer a cor que o outro escolher.
    private func balancedPoint(_ state: GomokuState, _ random: inout SeededGenerator) throws -> GridPoint {
        guard state.board.count > 0 else {
            return GridPoint(4 + random.int(below: 7), 4 + random.int(below: 7))
        }
        let points = random.shuffled(nearbyPoints(state.board, reach: 3)).prefix(12)
        return try pick(Array(points), state, &random) { -abs($0) }
    }

    /// A casa com a maior nota, vista de quem põe a pedra e ajustada por `judge`.
    private func pick(_ points: [GridPoint], _ state: GomokuState, _ random: inout SeededGenerator,
                      judge: (Int) -> Int) throws -> GridPoint {
        var best: (point: GridPoint, score: Int)?
        for point in random.shuffled(points) {
            var board = state.board
            board.place(state.colorToMove, at: point)
            let score = judge(-(try value(node(board, state.colorToMove.opposite, state), share: points.count)))
            if best.map({ score > $0.score }) ?? true { best = (point, score) }
        }
        guard let best else { throw NoLegalMove() }
        return best.point
    }

    // MARK: Apoio

    private func node(_ board: GomokuBoard, _ color: GomokuColor, _ state: GomokuState) -> GomokuNode {
        GomokuNode(board: board, toMove: color, exactlyFive: state.exactlyFive, followsFours: skill.followsFours)
    }

    /// - Parameter share: em quantas buscas o esforço de uma jogada será dividido.
    private func limits(share: Int) -> SearchLimits {
        SearchLimits(depth: skill.depth, nodes: skill.nodes == .max ? .max : skill.nodes / share,
                     time: timeLimit.map { $0 / share }, tableBits: level == .mestre && share == 1 ? 18 : 12)
    }

    private func value(_ node: GomokuNode, share: Int) throws -> Int {
        if node.isForced { return node.evaluation }
        // A jogada melhor da última iteração, se ela parou no meio, fica na frente sem nota.
        return try AlphaBeta<GomokuNode>(limits: limits(share: share)).run(from: node)
            .candidates.compactMap(\.score).max() ?? node.evaluation
    }

    private func nearbyPoints(_ board: GomokuBoard, reach: Int) -> [GridPoint] {
        let points = GomokuBoard.size.points
        let stones = points.filter { board.color(at: $0) != nil }
        return points.filter { point in
            board.color(at: point) == nil && stones.contains {
                abs($0.row - point.row) <= reach && abs($0.column - point.column) <= reach
            }
        }
    }

    private static func point(_ move: UInt8) -> GridPoint { GridPoint(Int(move) / 15, Int(move) % 15) }
}
