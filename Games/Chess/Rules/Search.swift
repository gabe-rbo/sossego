import Darwin

/// Busca alfa-beta com variação principal (PVS), numa única thread. Vive só durante um lance: toda a
/// memória é alocada na criação e liberada no fim, também quando a busca é cancelada.
struct Search: ~Copyable {
    static let mate = 30_000
    static let infinity = 31_000
    /// Notas além disto são mates forçados.
    static let mateBound = 29_000
    static let maxPly = 96

    struct RootMove {
        let move: PackedMove
        let position: ChessPosition
        /// Nota já decidida pelas regras (afogado, repetição...), sem precisar buscar.
        let settled: Int?
        /// Nota exata da última iteração, ou `nil` se ficou abaixo da janela.
        var score: Int?
    }

    private struct Entry {
        var key: UInt64
        var move: PackedMove
        var score: Int16
        var depth: Int8
        /// 0 vazio, 1 limite inferior, 2 limite superior, 3 exata.
        var bound: UInt8
    }

    private let evaluator = Evaluator()
    private let table: UnsafeMutablePointer<Entry>
    private let tableMask: Int
    private let moves: UnsafeMutablePointer<PackedMove>
    private let scores: UnsafeMutablePointer<Int32>
    private let killers: UnsafeMutablePointer<PackedMove>
    private let history: UnsafeMutablePointer<Int32>
    private let reductions: UnsafeMutablePointer<UInt8>
    /// Chaves da partida seguidas das chaves do caminho atual; a raiz fica em `rootIndex`.
    private let keys: UnsafeMutablePointer<UInt64>
    private let rootIndex: Int

    private let maxNodes: Int
    private let deadline: ContinuousClock.Instant?
    private let softDeadline: ContinuousClock.Instant?
    /// Os limites só valem depois da primeira iteração, para sempre haver uma escolha sensata.
    private var limitsApply = false
    private var nextPoll = 0
    private(set) var nodes = 0
    private(set) var stopped = false
    private(set) var cancelled = false

    init(previousKeys: [UInt64], maxNodes: Int, time: Duration?, tableBits: Int) {
        self.maxNodes = maxNodes
        let start = ContinuousClock.now
        deadline = time.map { start + $0 }
        softDeadline = time.map { start + $0 * 0.55 }
        let count = 1 << tableBits
        // `calloc` só ocupa memória de verdade nas páginas que a busca tocar.
        table = calloc(count, MemoryLayout<Entry>.stride)!.bindMemory(to: Entry.self, capacity: count)
        tableMask = count - 2
        moves = .allocate(capacity: (Self.maxPly + 1) * ChessPosition.maxMoves)
        scores = .allocate(capacity: (Self.maxPly + 1) * ChessPosition.maxMoves)
        killers = .allocate(capacity: (Self.maxPly + 2) * 2)
        killers.initialize(repeating: .none, count: (Self.maxPly + 2) * 2)
        history = .allocate(capacity: 2 * 4096)
        history.initialize(repeating: 0, count: 2 * 4096)
        reductions = .allocate(capacity: 64 * 64)
        for depth in 0..<64 {
            for index in 0..<64 {
                let value = depth == 0 || index == 0 ? 0 : 0.5 + log(Double(depth)) * log(Double(index)) / 2.2
                reductions[depth * 64 + index] = UInt8(value)
            }
        }
        rootIndex = previousKeys.count
        keys = .allocate(capacity: rootIndex + Self.maxPly + 2)
        for (index, key) in previousKeys.enumerated() { keys[index] = key }
    }

    deinit {
        free(table)
        moves.deallocate()
        scores.deallocate()
        killers.deallocate()
        history.deallocate()
        reductions.deallocate()
        keys.deallocate()
    }

    // MARK: Raiz

    /// Aprofunda até `maxDepth` ou até o limite. Devolve os lances em ordem, o melhor primeiro; têm nota
    /// exata os que ficam a até `margin` centipeões do melhor.
    mutating func run(
        from root: ChessPosition, legal: [PackedMove], maxDepth: Int, margin: Int
    ) -> (moves: [RootMove], depth: Int) {
        keys[rootIndex] = root.key
        var list: [RootMove] = []
        for move in legal {
            var next = root
            next.make(move)
            list.append(RootMove(move: move, position: next, settled: settledScore(next), score: nil))
        }
        var completed = 0
        nextPoll = 1024

        for depth in 1...max(1, min(maxDepth, Self.maxPly / 2)) {
            var best = -Self.infinity, bestIndex = 0
            var current = list
            for index in current.indices {
                let floor = max(-Self.infinity, best - (margin > 0 ? margin + 1 : 0))
                let score = current[index].settled
                    ?? searchChild(current[index].position, depth - 1, floor, Self.infinity, 0, reduction: 0, first: index == 0)
                if stopped { break }
                current[index].score = score > floor ? score : nil
                if score > best { (best, bestIndex) = (score, index) }
            }
            if cancelled { return ([], completed) }
            if stopped {
                // O lance principal é buscado primeiro, então quem o superou numa iteração incompleta é melhor.
                if margin == 0, bestIndex > 0 {
                    list.remove(at: bestIndex)
                    list.insert(current[bestIndex], at: 0)
                }
                break
            }
            completed = depth
            limitsApply = true
            // Ordenação estável: quem ficou sem nota mantém a ordem da iteração anterior.
            list = current.enumerated().sorted {
                let a = $0.element.score ?? -Self.infinity, b = $1.element.score ?? -Self.infinity
                return a != b ? a > b : $0.offset < $1.offset
            }.map(\.element)
            if abs(best) > Self.mateBound, Self.mate - abs(best) <= depth { break }
            // Uma iteração nova custa mais que todas as anteriores juntas.
            if nodes >= maxNodes { break }
            if let softDeadline, ContinuousClock.now >= softDeadline { break }
            nextPoll = min(nodes + 1024, maxNodes)
        }
        return (list, completed)
    }

    /// Nota de uma posição que já encerra a partida, vista por quem fez o lance.
    private func settledScore(_ p: ChessPosition) -> Int? {
        if !p.hasLegalMove { return p.isInCheck ? Self.mate - 1 : 0 }
        var occurrences = 0
        for index in 0...rootIndex where keys[index] == p.key { occurrences += 1 }
        return occurrences >= 2 || p.halfmoveClock >= 100 || p.hasInsufficientMaterial ? 0 : nil
    }

    // MARK: Limites

    private mutating func poll() {
        if Task.isCancelled {
            cancelled = true
            stopped = true
        }
        nextPoll = nodes + 1024
        guard limitsApply else { return }
        nextPoll = min(nextPoll, maxNodes)
        if nodes >= maxNodes { stopped = true }
        if let deadline, ContinuousClock.now >= deadline { stopped = true }
    }

    // MARK: Alfa-beta

    /// Busca uma posição filha com janela nula primeiro e reabre só quando precisa.
    /// `ply` é a distância do pai até a raiz.
    @inline(__always) private mutating func searchChild(
        _ child: ChessPosition, _ depth: Int, _ alpha: Int, _ beta: Int, _ ply: Int, reduction: Int, first: Bool
    ) -> Int {
        let inCheck = child.isInCheck
        if !first {
            var score = -negamax(child, inCheck, depth - reduction, -alpha - 1, -alpha, ply + 1, canPass: true)
            if score > alpha, reduction > 0, !stopped {
                score = -negamax(child, inCheck, depth, -alpha - 1, -alpha, ply + 1, canPass: true)
            }
            if score <= alpha || score >= beta || stopped { return score }
        }
        return -negamax(child, inCheck, depth, -beta, -alpha, ply + 1, canPass: true)
    }

    private mutating func negamax(
        _ p: ChessPosition, _ inCheck: Bool, _ requestedDepth: Int, _ alphaIn: Int, _ betaIn: Int, _ ply: Int,
        canPass: Bool
    ) -> Int {
        let depth = requestedDepth + (inCheck ? 1 : 0)
        keys[rootIndex + ply] = p.key
        if p.halfmoveClock >= 4, isRepetition(p, ply) { return 0 }
        if depth <= 0 { return quiescence(p, inCheck, alphaIn, betaIn, ply) }

        nodes &+= 1
        if nodes >= nextPoll { poll() }
        if stopped { return 0 }
        if p.hasInsufficientMaterial { return 0 }
        if p.halfmoveClock >= 100 { return inCheck && !p.hasLegalMove ? -Self.mate + ply : 0 }
        if ply >= Self.maxPly { return evaluator.evaluate(p) }

        // Nem o melhor mate possível daqui supera um mate mais curto já encontrado.
        var alpha = max(alphaIn, -Self.mate + ply)
        let beta = min(betaIn, Self.mate - ply - 1)
        if alpha >= beta { return alpha }
        let isPV = beta - alpha > 1

        var hashMove = PackedMove.none
        if let entry = probe(p.key) {
            hashMove = entry.move
            // Perto dos cinquenta lances a mesma posição vale outra coisa.
            if !isPV, Int(entry.depth) >= depth, p.halfmoveClock < 80 {
                let score = Self.fromTable(Int(entry.score), ply)
                if entry.bound == 3 || entry.bound == 1 && score >= beta || entry.bound == 2 && score <= alpha { return score }
            }
        }

        let eval = inCheck ? -Self.infinity : evaluator.evaluate(p)
        if !isPV, !inCheck, abs(beta) < Self.mateBound {
            if depth <= 6, eval - 80 * depth >= beta { return eval }
            if canPass, depth >= 3, eval >= beta, hasPiecesToPass(p) {
                var next = p
                next.pass()
                let reduced = depth - 3 - depth / 4 - min(2, (eval - beta) / 200)
                let score = -negamax(next, false, reduced, -beta, -beta + 1, ply + 1, canPass: false)
                if stopped { return 0 }
                if score >= beta { return score > Self.mateBound ? beta : score }
            }
        }

        let list = moves + ply * ChessPosition.maxMoves
        let order = scores + ply * ChessPosition.maxMoves
        let count = p.generate(into: list)
        if count == 0 { return inCheck ? -Self.mate + ply : 0 }
        for index in 0..<count { order[index] = orderingScore(p, list[index], hashMove, ply) }

        let enemy = p.pieces(of: p.sideToMove.opposite)
        let originalAlpha = alpha
        var best = -Self.infinity, bestMove = PackedMove.none
        for index in 0..<count {
            Self.selectNext(list, order, index, count)
            let move = list[index]
            let isQuiet = enemy & Attacks.bit(move.to) == 0 && move.promotion == 0
            var next = p
            next.make(move)

            var reduction = 0
            if isQuiet, index > 0, !inCheck, best > -Self.mateBound {
                let givesCheck = next.isInCheck
                if !givesCheck {
                    if !isPV, depth <= 4 {
                        if index >= 4 + 3 * depth * depth { continue }
                        if eval + 90 * depth + 60 <= alpha { continue }
                    }
                    if depth >= 3, index >= 3 {
                        reduction = Int(reductions[min(depth, 63) * 64 + min(index, 63)])
                        if isPV { reduction -= 1 }
                        if move == killers[ply * 2] || move == killers[ply * 2 + 1] { reduction -= 1 }
                        reduction = max(0, min(reduction, depth - 2))
                    }
                }
            }

            let score = searchChild(next, depth - 1, alpha, beta, ply, reduction: reduction, first: index == 0)
            if stopped { return 0 }
            if score > best {
                best = score
                if score > alpha {
                    alpha = score
                    bestMove = move
                }
                if score >= beta {
                    if isQuiet { reward(move, p.sideToMove, depth, ply, tried: list, index) }
                    break
                }
            }
        }
        store(p.key, bestMove == .none ? hashMove : bestMove, Self.toTable(best, ply), depth,
              best >= beta ? 1 : best > originalAlpha ? 3 : 2)
        return best
    }

    /// Só capturas e promoções, até a posição se acalmar. Em xeque, todas as defesas.
    private mutating func quiescence(
        _ p: ChessPosition, _ inCheck: Bool, _ alphaIn: Int, _ beta: Int, _ ply: Int
    ) -> Int {
        nodes &+= 1
        if nodes >= nextPoll { poll() }
        if stopped || p.hasInsufficientMaterial { return 0 }
        if ply >= Self.maxPly { return evaluator.evaluate(p) }

        var alpha = alphaIn
        var best = -Self.infinity
        if !inCheck {
            best = evaluator.evaluate(p)
            if best >= beta { return best }
            alpha = max(alpha, best)
        }
        let quiet = best

        let list = moves + ply * ChessPosition.maxMoves
        let order = scores + ply * ChessPosition.maxMoves
        let count = p.generate(into: list, noisyOnly: !inCheck)
        if inCheck, count == 0 { return -Self.mate + ply }
        for index in 0..<count { order[index] = orderingScore(p, list[index], .none, ply) }

        for index in 0..<count {
            Self.selectNext(list, order, index, count)
            let move = list[index]
            if !inCheck, move.promotion == 0 {
                // Trocas que perdem material ficam no fim da ordem.
                if order[index] < 0 { break }
                if quiet + p.victimValue(move) + 150 <= alpha { continue }
            }
            var next = p
            next.make(move)
            let score = -quiescence(next, next.isInCheck, -beta, -alpha, ply + 1)
            if stopped { return 0 }
            if score > best {
                best = score
                if score >= beta { break }
                alpha = max(alpha, score)
            }
        }
        return best
    }

    /// Dentro da busca, uma única volta já conta como empate; em relação à partida, valem as três ocorrências.
    @inline(__always) private func isRepetition(_ p: ChessPosition, _ ply: Int) -> Bool {
        let current = rootIndex + ply
        let oldest = max(0, current - p.halfmoveClock)
        var index = current - 4, earlier = 0
        while index >= oldest {
            if keys[index] == p.key {
                earlier += 1
                if index > rootIndex || earlier >= 2 { return true }
            }
            index -= 2
        }
        return false
    }

    /// Passar a vez só é seguro quando não há risco de zugzwang: nunca com um só cavalo ou bispo.
    @inline(__always) private func hasPiecesToPass(_ p: ChessPosition) -> Bool {
        let own = p.pieces(of: p.sideToMove)
        return own & (p.rooks | p.queens) != 0 || (own & (p.knights | p.bishops)).nonzeroBitCount >= 2
    }

    // MARK: Ordem dos lances

    @inline(__always) private func orderingScore(
        _ p: ChessPosition, _ move: PackedMove, _ hashMove: PackedMove, _ ply: Int
    ) -> Int32 {
        if move == hashMove { return 1 << 30 }
        let isCapture = p.pieces(of: p.sideToMove.opposite) & Attacks.bit(move.to) != 0
        if move.promotion != 0 { return move.promotion == 4 ? 1 << 28 : -(1 << 28) }
        if isCapture {
            let victim = p.kind(at: move.to), attacker = p.kind(at: move.from)
            let value = Int32(victim.rawValue) * 8 - Int32(attacker.rawValue)
            let loses = attacker.exchangeValue > victim.exchangeValue && p.exchange(move) < 0
            return (loses ? -(1 << 26) : 1 << 26) + value
        }
        if move == killers[ply * 2] { return 1 << 25 }
        if move == killers[ply * 2 + 1] { return (1 << 25) - 1 }
        return history[historyIndex(move, p.sideToMove)]
    }

    @inline(__always) private func historyIndex(_ move: PackedMove, _ color: ChessColor) -> Int {
        Int(color.rawValue) &* 4096 &+ Int(move.raw & 4095)
    }

    @inline(__always) private static func selectNext(
        _ list: UnsafeMutablePointer<PackedMove>, _ order: UnsafeMutablePointer<Int32>, _ start: Int, _ count: Int
    ) {
        var best = start
        var index = start + 1
        while index < count {
            if order[index] > order[best] { best = index }
            index &+= 1
        }
        guard best != start else { return }
        (list[start], list[best]) = (list[best], list[start])
        (order[start], order[best]) = (order[best], order[start])
    }

    /// Guarda o lance quieto que refutou a posição e rebaixa os que foram tentados antes.
    private func reward(
        _ move: PackedMove, _ color: ChessColor, _ depth: Int, _ ply: Int,
        tried: UnsafeMutablePointer<PackedMove>, _ count: Int
    ) {
        if killers[ply * 2] != move {
            killers[ply * 2 + 1] = killers[ply * 2]
            killers[ply * 2] = move
        }
        let bonus = Int32(min(depth * depth, 400))
        func adjust(_ move: PackedMove, _ amount: Int32) {
            let index = historyIndex(move, color)
            // A parcela proporcional mantém o valor dentro de ±16384.
            history[index] += amount * 32 - history[index] * bonus / 512
        }
        adjust(move, bonus)
        for index in 0..<count { adjust(tried[index], -bonus) }
    }

    // MARK: Tabela de transposição

    /// Mates são guardados pela distância até a posição, não até a raiz.
    @inline(__always) private static func toTable(_ score: Int, _ ply: Int) -> Int {
        score > mateBound ? score + ply : score < -mateBound ? score - ply : score
    }
    @inline(__always) private static func fromTable(_ score: Int, _ ply: Int) -> Int {
        score > mateBound ? score - ply : score < -mateBound ? score + ply : score
    }

    /// Cada chave tem dois lugares: o primeiro guarda a busca mais funda, o segundo a mais recente.
    @inline(__always) private func probe(_ key: UInt64) -> Entry? {
        let slot = table + (Int(truncatingIfNeeded: key) & tableMask)
        if slot[0].key == key, slot[0].bound != 0 { return slot[0] }
        if slot[1].key == key, slot[1].bound != 0 { return slot[1] }
        return nil
    }

    @inline(__always) private func store(_ key: UInt64, _ move: PackedMove, _ score: Int, _ depth: Int, _ bound: UInt8) {
        let slot = table + (Int(truncatingIfNeeded: key) & tableMask)
        let entry = Entry(key: key, move: move, score: Int16(clamping: score), depth: Int8(clamping: depth), bound: bound)
        slot[slot[0].key == key || depth >= Int(slot[0].depth) ? 0 : 1] = entry
    }
}

// MARK: Trocas

extension ChessPiece.Kind {
    /// Valor para comparar trocas. O do rei impede que ele "capture" uma peça defendida.
    @inline(__always) var exchangeValue: Int {
        switch self {
        case .pawn: 100
        case .knight: 310
        case .bishop: 325
        case .rook: 500
        case .queen: 950
        case .king: 20_000
        }
    }
}

extension ChessPosition {
    /// Passa a vez. Zera o contador para que a busca não procure repetições através do passe.
    mutating func pass() {
        key ^= Zobrist.enPassant(enPassant) ^ Zobrist.blackToMove
        enPassant = 64
        halfmoveClock = 0
        sideToMove = sideToMove.opposite
    }

    @inline(__always) func victimValue(_ move: PackedMove) -> Int {
        occupied & Attacks.bit(move.to) == 0 ? 100 : kind(at: move.to).exchangeValue
    }

    /// Saldo material da sequência de capturas na casa de destino, com cada lado usando a peça mais barata.
    func exchange(_ move: PackedMove) -> Int {
        victimValue(move) - bestExchange(
            on: move.to, target: kind(at: move.from).exchangeValue, by: sideToMove.opposite,
            occupied: occupied ^ Attacks.bit(move.from))
    }

    private func bestExchange(on square: Int, target: Int, by color: ChessColor, occupied: Bitboard) -> Int {
        let attackers = attackers(of: square, by: color, occupied: occupied) & occupied
        guard attackers != 0 else { return 0 }
        let kind: ChessPiece.Kind =
            attackers & pawns != 0 ? .pawn : attackers & knights != 0 ? .knight : attackers & bishops != 0 ? .bishop
            : attackers & rooks != 0 ? .rook : attackers & queens != 0 ? .queen : .king
        let from = attackers & bitboard(kind)
        let reply = bestExchange(
            on: square, target: kind.exchangeValue, by: color.opposite, occupied: occupied ^ (from & (0 &- from)))
        return max(0, target - reply)
    }
}
