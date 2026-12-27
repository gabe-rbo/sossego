import SearchKit
import SuiteCore

/// Um adversário para as damas chinesas.
///
/// Os níveis mudam só quantas jogadas ele vê à frente e quanto sorteia entre as boas.
public struct StarComputer: ComputerPlayer {
    public typealias Rules = DamasChinesasRules

    struct Skill: Equatable {
        /// Jogadas à frente, contando as respostas.
        var depth: Int
        var nodes = Int.max
        /// Sorteia entre as jogadas até este tanto piores que a melhor. Uma linha de avanço vale perto de 50.
        var margin: Int
        /// Chance, em dez, de olhar só o próprio avanço e sortear largo.
        var slips = 0
        /// Procura a sequência mais curta até o fim quando os outros já não atrapalham.
        var width = 0
    }

    var skill: Skill
    var timeLimit: Duration?
    var taste = StarTaste.standard

    public init(level: ComputerLevel, timeLimit: Duration? = .seconds(2)) {
        skill = switch level {
        case .iniciante: Skill(depth: 1, margin: 260, slips: 5)
        case .casual: Skill(depth: 1, margin: 70, slips: 1)
        case .intermediario: Skill(depth: 1, margin: 10, width: 20)
        case .forte: Skill(depth: 3, nodes: 40_000, margin: 6, width: 60)
        case .mestre: Skill(depth: 12, nodes: 600_000, margin: 0, width: 500)
        }
        self.timeLimit = timeLimit
    }

    public func chooseMove(from state: StarState, seat: Seat, random: inout SeededGenerator) throws -> Rules.Move {
        let board = StarBoard(state, me: seat.index, taste: taste)
        return try withExtendedLifetime(board) {
            let root = StarNode(state, board: board)
            if skill.slips > 0, random.chance(skill.slips, in: 10) {
                var moves: [StarNode.Move] = []
                root.generate(into: &moves, lowest: 0)
                if let move = random.element(of: moves) { return Rules.Move(from: Int(move.from), to: Int(move.to)) }
            }
            if skill.width > 0, root.isRace, let move = try StarRace(width: skill.width).firstMove(from: root) {
                return Rules.Move(from: Int(move.from), to: Int(move.to))
            }
            // Com seis, ninguém sabe o que vai encontrar na próxima vez: ver mais longe não rendeu nenhuma vitória a mais.
            let depth = state.players == 6 ? min(skill.depth, 3) : skill.depth
            let search = AlphaBeta<StarNode>(limits: SearchLimits(depth: depth, nodes: skill.nodes, time: timeLimit, tableBits: 17))
            guard let move = try search.run(from: root, margin: skill.margin).pick(margin: skill.margin, random: &random) else {
                throw CancellationError()
            }
            return Rules.Move(from: Int(move.from), to: Int(move.to))
        }
    }
}

/// A sequência mais curta até o destino, só com as próprias peças: uma busca em feixe, que guarda as melhores
/// posições de cada etapa.
struct StarRace {
    let width: Int

    private struct Track {
        let node: StarNode
        let first: StarNode.Move
        let score: Int
    }

    func firstMove(from root: StarNode) throws -> StarNode.Move? {
        var root = root
        root.isAlone = true
        var seen: Set<UInt128> = []
        var beam: [Track] = []
        for length in 0..<40 {
            try Task.checkCancellation()
            var next: [Track] = []
            func expand(_ node: StarNode, _ first: StarNode.Move?) -> StarNode.Move? {
                var moves: [StarNode.Move] = []
                // Dentro do destino, às vezes é preciso abrir caminho com um passo para trás.
                node.generate(into: &moves, lowest: -1)
                for move in moves {
                    let child = node.applying(move)
                    if child.isWon { return first ?? move }
                    guard seen.insert(child.occupiedByMe).inserted else { continue }
                    next.append(Track(node: child, first: first ?? move, score: child.evaluation))
                }
                return nil
            }
            if length == 0 {
                if let move = expand(root, nil) { return move }
            } else {
                for track in beam { if let move = expand(track.node, track.first) { return move } }
            }
            guard !next.isEmpty else { return nil }
            // A ordenação precisa ser a mesma sempre: em empates vale quem veio antes.
            beam = next.enumerated().sorted { ($0.element.score, $1.offset) > ($1.element.score, $0.offset) }
                .prefix(width).map(\.element)
        }
        return nil
    }
}
