import SuiteCore

/// Busca alfa-beta com variação principal, numa thread só. Crie uma por jogada e descarte depois.
///
/// O código é `@inlinable` para o compilador gerar uma versão própria para cada jogo.
public final class AlphaBeta<Position: SearchPosition> {
    public struct Candidate {
        public let move: Position.Move
        /// Exata para jogadas a até `margin` da melhor; `nil` para as demais.
        public var score: Int?

        @inlinable init(move: Position.Move, score: Int?) {
            self.move = move
            self.score = score
        }
    }

    public struct Result {
        /// Da melhor para a pior. Vazio se não há jogada legal.
        public let candidates: [Candidate]
        public let depth: Int
        public let nodes: Int

        @inlinable init(candidates: [Candidate], depth: Int, nodes: Int) {
            self.candidates = candidates
            self.depth = depth
            self.nodes = nodes
        }
    }

    @usableFromInline struct Entry {
        @usableFromInline var key: UInt64
        @usableFromInline var score: Int16
        @usableFromInline var depth: Int16
        /// Posição da melhor jogada na ordem de geração, ou -1.
        @usableFromInline var move: Int16
        /// 0 vazio, 1 limite inferior, 2 limite superior, 3 exata.
        @usableFromInline var bound: UInt8

        @inlinable init(key: UInt64, score: Int16, depth: Int16, move: Int16, bound: UInt8) {
            self.key = key
            self.score = score
            self.depth = depth
            self.move = move
            self.bound = bound
        }
    }

    @usableFromInline static var maxPly: Int { 100 }

    @usableFromInline let limits: SearchLimits
    @usableFromInline let deadline: ContinuousClock.Instant?
    @usableFromInline let table: UnsafeMutablePointer<Entry>
    @usableFromInline let tableMask: Int
    @usableFromInline let history: UnsafeMutablePointer<Int32>
    /// Chaves da partida seguidas das do caminho atual.
    @usableFromInline var keys: [UInt64]
    @usableFromInline let rootIndex: Int
    @usableFromInline var moves: [[Position.Move]]
    @usableFromInline var orders: [[Int32]]
    @usableFromInline var nodes = 0
    @usableFromInline var nextPoll = 2048
    /// Os limites só valem depois da primeira iteração, para sempre haver uma escolha.
    @usableFromInline var limitsApply = false
    @usableFromInline var isStopped = false

    /// - Parameter previousKeys: chaves das posições anteriores da partida, em ordem, para ver repetições.
    @inlinable public init(limits: SearchLimits, previousKeys: [UInt64] = []) {
        self.limits = limits
        deadline = limits.time.map { ContinuousClock.now + $0 }
        let count = 1 << max(4, limits.tableBits)
        table = .allocate(capacity: count)
        table.initialize(repeating: Entry(key: 0, score: 0, depth: 0, move: -1, bound: 0), count: count)
        tableMask = count - 2
        history = .allocate(capacity: Position.historySize)
        history.initialize(repeating: 0, count: Position.historySize)
        rootIndex = previousKeys.count
        keys = previousKeys + Array(repeating: 0, count: Self.maxPly + 2)
        moves = Array(repeating: [], count: Self.maxPly + 2)
        orders = Array(repeating: [], count: Self.maxPly + 2)
    }

    @inlinable deinit {
        table.deallocate()
        history.deallocate()
    }

    // MARK: Raiz

    /// - Parameter margin: jogadas até este tanto piores que a melhor recebem nota exata, para sortear entre elas.
    @inlinable public func run(from root: Position, margin: Int = 0) throws -> Result {
        try Task.checkCancellation()
        var legal: [Position.Move] = []
        root.generateMoves(into: &legal, noisyOnly: false)
        guard !legal.isEmpty else { return Result(candidates: [], depth: 0, nodes: 0) }
        keys[rootIndex] = root.key
        var list = legal.map { Candidate(move: $0, score: nil) }
        if list.count == 1 {
            list[0].score = 0
            return Result(candidates: list, depth: 0, nodes: 0)
        }

        var completed = 0
        for depth in 1...max(1, min(limits.depth, Self.maxPly / 2)) {
            var current = list
            var best = -SearchScore.infinity, bestIndex = 0
            for index in current.indices {
                let child = root.applying(current[index].move)
                let floor = max(-SearchScore.infinity, best - (margin > 0 ? margin + 1 : 0))
                var score: Int
                if index > 0 {
                    // Só abre a janela para quem pode entrar na margem.
                    score = -search(child, depth - 1, -floor - 1, -floor, 1)
                    if score > floor, !isStopped {
                        score = -search(child, depth - 1, -SearchScore.infinity, -floor, 1)
                    }
                } else {
                    score = -search(child, depth - 1, -SearchScore.infinity, SearchScore.infinity, 1)
                }
                if isStopped { break }
                current[index].score = score > floor ? score : nil
                if score > best { (best, bestIndex) = (score, index) }
            }
            try Task.checkCancellation()
            if isStopped {
                // A melhor da iteração anterior é buscada primeiro, então quem a superou agora é melhor.
                if margin == 0, bestIndex > 0 { list.insert(list.remove(at: bestIndex), at: 0) }
                break
            }
            completed = depth
            limitsApply = true
            // Ordenação estável: quem ficou sem nota mantém a ordem da iteração anterior.
            list = current.enumerated().sorted {
                let a = $0.element.score ?? -SearchScore.infinity, b = $1.element.score ?? -SearchScore.infinity
                return a != b ? a > b : $0.offset < $1.offset
            }.map(\.element)
            if abs(best) >= SearchScore.win - depth { break }
            if nodes >= limits.nodes { break }
            nextPoll = min(nodes + 2048, limits.nodes)
        }
        return Result(candidates: list, depth: completed, nodes: nodes)
    }

    @usableFromInline func poll() {
        if Task.isCancelled { isStopped = true }
        nextPoll = nodes + 2048
        guard limitsApply else { return }
        nextPoll = min(nextPoll, max(nodes + 1, limits.nodes))
        if nodes >= limits.nodes { isStopped = true }
        if let deadline, ContinuousClock.now >= deadline { isStopped = true }
    }

    // MARK: Alfa-beta

    @inlinable func search(_ p: Position, _ depth: Int, _ alphaIn: Int, _ beta: Int, _ ply: Int) -> Int {
        nodes &+= 1
        if nodes >= nextPoll { poll() }
        if isStopped { return 0 }
        let key = p.key
        keys[rootIndex + ply] = key
        if p.isDrawnByCount || p.reversiblePlies >= 4 && isRepetition(key, p.reversiblePlies, ply) { return 0 }
        if ply >= Self.maxPly { return p.evaluation }

        let isCalm = depth <= 0
        var alpha = alphaIn
        var best = -SearchScore.infinity
        var hashMove = -1
        let isPV = beta - alpha > 1
        if !isCalm, let entry = probe(key) {
            hashMove = Int(entry.move)
            if !isPV, Int(entry.depth) >= depth {
                let score = Self.fromTable(Int(entry.score), ply)
                if entry.bound == 3 || entry.bound == 1 && score >= beta || entry.bound == 2 && score <= alpha {
                    return score
                }
            }
        }

        moves[ply].removeAll(keepingCapacity: true)
        p.generateMoves(into: &moves[ply], noisyOnly: isCalm)
        let count = moves[ply].count
        if isCalm {
            if count == 0 { return p.evaluation }
            if !p.mustPlayNoisy {
                best = p.evaluation
                if best >= beta { return best }
                alpha = max(alpha, best)
            }
        } else if count == 0 {
            let score = p.scoreWithoutMoves
            return score > 0 ? score - ply : score < 0 ? score + ply : 0
        }

        orders[ply].removeAll(keepingCapacity: true)
        for index in 0..<count {
            let move = moves[ply][index]
            orders[ply].append(index == hashMove ? 1 << 30 : p.isQuiet(move) ? history[p.historyIndex(move)] : 1 << 28)
        }
        // Uma resposta única não gasta profundidade: a linha forçada se resolve inteira.
        let nextDepth = count == 1 ? depth : depth - 1
        let alphaStart = alpha
        var bestMove = -1
        for rank in 0..<count {
            var index = 0
            var order = Int32.min
            for other in 0..<count where orders[ply][other] > order { (index, order) = (other, orders[ply][other]) }
            orders[ply][index] = .min
            let move = moves[ply][index]
            let isQuiet = p.isQuiet(move)
            let child = p.applying(move)

            var score: Int
            if rank == 0 || isCalm {
                score = -search(child, nextDepth, -beta, -alpha, ply + 1)
            } else {
                let reduction = isQuiet && depth >= 3 && rank >= 3 ? (rank >= 8 && depth >= 6 ? 2 : 1) : 0
                score = -search(child, nextDepth - reduction, -alpha - 1, -alpha, ply + 1)
                if score > alpha, reduction > 0 { score = -search(child, nextDepth, -alpha - 1, -alpha, ply + 1) }
                if score > alpha, score < beta { score = -search(child, nextDepth, -beta, -alpha, ply + 1) }
            }
            if isStopped { return 0 }
            if score > best {
                best = score
                bestMove = index
                alpha = max(alpha, score)
                if score >= beta {
                    if isQuiet, !isCalm { reward(p, ply, best: index, depth) }
                    break
                }
            }
        }
        if !isCalm {
            store(key, Self.toTable(best, ply), depth, bestMove, best >= beta ? 1 : best > alphaStart ? 3 : 2)
        }
        return best
    }

    /// Dentro da busca, uma volta já conta como empate; em relação à partida valem as três ocorrências.
    @inlinable func isRepetition(_ key: UInt64, _ reversible: Int, _ ply: Int) -> Bool {
        let current = rootIndex + ply
        let oldest = max(0, current - reversible)
        var index = current - 4, earlier = 0
        while index >= oldest {
            if keys[index] == key {
                earlier += 1
                if index > rootIndex || earlier >= 2 { return true }
            }
            index -= 2
        }
        return false
    }

    /// Aproxima o histórico da jogada que cortou de um teto e o das tentadas antes de um piso.
    @inlinable func reward(_ p: Position, _ ply: Int, best: Int, _ depth: Int) {
        let bonus = Int32(min(depth * depth, 400))
        for index in moves[ply].indices where index == best || orders[ply][index] == .min {
            let move = moves[ply][index]
            guard p.isQuiet(move) else { continue }
            let slot = p.historyIndex(move)
            history[slot] += (index == best ? bonus : -bonus) * 32 - history[slot] * bonus / 512
        }
    }

    // MARK: Tabela de transposição

    /// Resultados certos são guardados pela distância até a posição, não até a raiz.
    @inlinable static func toTable(_ score: Int, _ ply: Int) -> Int {
        score > SearchScore.decisive ? score + ply : score < -SearchScore.decisive ? score - ply : score
    }

    @inlinable static func fromTable(_ score: Int, _ ply: Int) -> Int {
        score > SearchScore.decisive ? score - ply : score < -SearchScore.decisive ? score + ply : score
    }

    /// Cada chave tem dois lugares: o primeiro guarda a busca mais funda, o segundo a mais recente.
    @inlinable func probe(_ key: UInt64) -> Entry? {
        let slot = table + (Int(truncatingIfNeeded: key) & tableMask)
        if slot[0].key == key, slot[0].bound != 0 { return slot[0] }
        if slot[1].key == key, slot[1].bound != 0 { return slot[1] }
        return nil
    }

    @inlinable func store(_ key: UInt64, _ score: Int, _ depth: Int, _ move: Int, _ bound: UInt8) {
        let slot = table + (Int(truncatingIfNeeded: key) & tableMask)
        slot[slot[0].key == key || depth >= Int(slot[0].depth) ? 0 : 1] = Entry(
            key: key, score: Int16(clamping: score), depth: Int16(clamping: depth), move: Int16(move), bound: bound)
    }
}

extension AlphaBeta.Result {
    /// Sorteia entre as jogadas quase tão boas quanto a melhor, com mais peso para as melhores. Uma vitória
    /// encontrada nunca é trocada por outra coisa.
    @inlinable public func pick(margin: Int, random: inout SeededGenerator) -> Position.Move? {
        guard let first = candidates.first else { return nil }
        guard margin > 0, let best = first.score, best < SearchScore.decisive else { return first.move }
        let close = candidates.compactMap { candidate in
            candidate.score.flatMap { $0 >= best - margin ? (move: candidate.move, weight: margin - (best - $0) + 1) : nil }
        }
        var ticket = random.int(below: close.reduce(0) { $0 + $1.weight })
        for candidate in close {
            ticket -= candidate.weight
            if ticket < 0 { return candidate.move }
        }
        return first.move
    }
}

/// Acrescenta `value` a uma chave, com a mistura final do SplitMix64 (domínio público). A multiplicação separa os dois
/// lados: sem ela, `mixKey(0, 1)` e `mixKey(1, 0)` seriam iguais.
@inlinable public func mixKey(_ seed: UInt64, _ value: UInt64) -> UInt64 {
    var z = ((seed &* 0xD6E8_FEB8_6659_FD93) ^ value) &+ 0x9E37_79B9_7F4A_7C15
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
}
