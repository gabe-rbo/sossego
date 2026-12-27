import SuiteCore

public typealias ChessLevel = ComputerLevel

/// O que cada nível muda no xadrez.
extension ComputerLevel {
    /// Tempo máximo por lance no app. Só o Mestre costuma usá-lo inteiro.
    fileprivate var timeLimit: Duration {
        switch self {
        case .iniciante, .casual, .intermediario: .milliseconds(300)
        case .forte: .milliseconds(700)
        case .mestre: .milliseconds(1500)
        }
    }

    /// Meios-lances que o computador enxerga antes das trocas de peças.
    fileprivate var maxDepth: Int {
        switch self {
        case .iniciante: 1
        case .casual: 2
        case .intermediario: 4
        case .forte: 7
        case .mestre: 48
        }
    }

    /// Logaritmo do número de posições lembradas, de 16 bytes cada: no máximo 16 MB.
    fileprivate var tableBits: Int {
        switch self {
        case .iniciante, .casual: 14
        case .intermediario, .forte: 18
        case .mestre: 20
        }
    }

    /// Quanto o lance escolhido pode ser pior que o melhor encontrado, em centipeões. Os níveis fracos
    /// variam sempre e às vezes se distraem; os fortes variam só na abertura.
    fileprivate func margin(moveNumber: Int, random: inout SeededGenerator) -> Int {
        switch self {
        case .iniciante: random.chance(1, in: 8) ? 120 : 50
        case .casual: random.chance(1, in: 8) ? 100 : 45
        case .intermediario: moveNumber <= 10 ? 30 : 10
        case .forte: moveNumber <= 6 ? 20 : 0
        case .mestre: moveNumber <= 4 ? 12 : 0
        }
    }
}

/// Adversário do xadrez: busca alfa-beta leve, numa única thread e sem guardar nada entre os lances.
public struct ChessComputer: ComputerPlayer {
    public typealias Rules = ChessRules

    public enum Limit: Hashable, Sendable {
        /// Reproduzível: a mesma entrada dá sempre o mesmo lance. É um alvo, com pequena folga.
        case nodes(Int)
        case time(Duration)
    }

    /// O lance escolhido e o que a busca descobriu.
    public struct Analysis: Hashable, Sendable {
        public let move: ChessMove
        /// Nota do lance em centipeões para quem joga. Além de ±29.000 é mate forçado.
        public let score: Int
        /// Meios-lances completados e posições visitadas. Zero quando o lance é único.
        public let depth: Int
        public let nodes: Int
    }

    /// Não há lance legal na posição.
    public struct NoLegalMove: Error {}

    public let level: ChessLevel
    public let limit: Limit

    /// Sem `limit`, usa o tempo do nível.
    public init(level: ChessLevel, limit: Limit? = nil) {
        self.level = level
        self.limit = limit ?? .time(level.timeLimit)
    }

    public func chooseMove(
        from observation: ChessObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> ChessMove {
        try analyze(observation, random: &random).move
    }

    /// O mesmo que `chooseMove`, com a nota e o esforço da busca. Serve também para dar dicas.
    public func analyze(_ observation: ChessObservation, random: inout SeededGenerator) throws -> Analysis {
        try Task.checkCancellation()
        let position = observation.position
        let legal = position.packedLegalMoves()
        guard let first = legal.first else { throw NoLegalMove() }
        if legal.count == 1 { return Analysis(move: first.publicMove, score: position.evaluation, depth: 0, nodes: 0) }

        let margin = level.margin(moveNumber: position.fullmoveNumber, random: &random)
        // Com poucas peças cada lance é mais simples; ver um pouco mais longe evita finais sem rumo.
        let maxDepth = level.maxDepth + (position.occupied.nonzeroBitCount <= 8 ? 2 : 0)
        var search = switch limit {
        case .nodes(let count):
            Search(previousKeys: observation.previousKeys, maxNodes: max(1, count), time: nil,
                   tableBits: min(level.tableBits, max(10, Int.bitWidth - max(1, count).leadingZeroBitCount)))
        case .time(let time):
            Search(previousKeys: observation.previousKeys, maxNodes: .max, time: time, tableBits: level.tableBits)
        }
        let (moves, depth) = search.run(from: position, legal: legal, maxDepth: maxDepth, margin: margin)
        if search.cancelled { throw CancellationError() }

        let chosen = Self.pick(moves, margin: margin, random: &random)
        return Analysis(move: chosen.move.publicMove, score: chosen.score ?? 0, depth: depth, nodes: search.nodes)
    }

    /// Sorteia entre os lances quase tão bons quanto o melhor, com mais peso para os melhores.
    /// Um mate encontrado nunca é trocado por outra coisa.
    private static func pick(
        _ moves: [Search.RootMove], margin: Int, random: inout SeededGenerator
    ) -> Search.RootMove {
        guard margin > 0, let best = moves[0].score, best < Search.mateBound else { return moves[0] }
        let candidates = moves.compactMap { move in
            move.score.flatMap { $0 >= best - margin ? (move: move, weight: margin - (best - $0) + 1) : nil }
        }
        var ticket = random.int(below: candidates.reduce(0) { $0 + $1.weight })
        for candidate in candidates {
            ticket -= candidate.weight
            if ticket < 0 { return candidate.move }
        }
        return moves[0]
    }
}

extension ChessPosition {
    /// Avaliação estática em centipeões para quem tem a vez, sem busca.
    public var evaluation: Int { Evaluator().evaluate(self) }
}
