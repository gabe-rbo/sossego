import SuiteCore

/// Gerador rápido para a busca, que roda dentro deste módulo.
struct GoDice {
    private var state: UInt64
    init(seed: UInt64) { state = seed | 1 }

    @inline(__always) mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    @inline(__always) mutating func int(below bound: Int) -> Int {
        Int(truncatingIfNeeded: (UInt64(UInt32(truncatingIfNeeded: next() >> 16)) &* UInt64(bound)) >> 32)
    }
}

/// Um tabuleiro de go feito para jogar milhares de partidas por segundo.
///
/// Tem uma borda em volta, para não testar limites. Cada grupo guarda a soma, a soma dos quadrados e o número das suas
/// liberdades, contadas uma vez por pedra vizinha: só com uma liberdade distinta vale `número × quadrados = soma²`.
final class GoSim {
    static let empty: UInt8 = 0, border: UInt8 = 3

    let side: Int
    let stride: Int
    let total: Int
    let color: UnsafeMutablePointer<UInt8>
    private let head: UnsafeMutablePointer<Int32>
    private let nextStone: UnsafeMutablePointer<Int32>
    private let libertyCount: UnsafeMutablePointer<Int32>
    private let libertySum: UnsafeMutablePointer<Int32>
    private let libertySquares: UnsafeMutablePointer<Int32>
    /// As casas vazias, sem ordem.
    let empties: UnsafeMutablePointer<Int32>
    private let emptySlot: UnsafeMutablePointer<Int32>
    private(set) var emptyCount = 0
    /// A casa em que a última captura de uma pedra só não pode ser respondida.
    private(set) var ko = 0
    var turn: UInt8 = 1
    /// As duas últimas jogadas; zero é passe ou começo.
    private(set) var last = 0
    private(set) var beforeLast = 0

    init(side: Int) {
        self.side = side
        stride = side + 2
        total = stride * stride
        color = .allocate(capacity: total)
        head = .allocate(capacity: total)
        nextStone = .allocate(capacity: total)
        libertyCount = .allocate(capacity: total)
        libertySum = .allocate(capacity: total)
        libertySquares = .allocate(capacity: total)
        empties = .allocate(capacity: total)
        emptySlot = .allocate(capacity: total)
        for list in [head, nextStone, libertyCount, libertySum, libertySquares, empties, emptySlot] {
            list.initialize(repeating: 0, count: total)
        }
        color.initialize(repeating: Self.border, count: total)
        for row in 0..<side { for column in 0..<side { addEmpty(index(row, column)) } }
    }

    deinit {
        color.deallocate()
        for list in [head, nextStone, libertyCount, libertySum, libertySquares, empties, emptySlot] { list.deallocate() }
    }

    func copy(from other: GoSim) {
        color.update(from: other.color, count: total)
        head.update(from: other.head, count: total)
        nextStone.update(from: other.nextStone, count: total)
        libertyCount.update(from: other.libertyCount, count: total)
        libertySum.update(from: other.libertySum, count: total)
        libertySquares.update(from: other.libertySquares, count: total)
        empties.update(from: other.empties, count: other.emptyCount)
        emptySlot.update(from: other.emptySlot, count: total)
        (emptyCount, ko, turn, last, beforeLast) = (other.emptyCount, other.ko, other.turn, other.last, other.beforeLast)
    }

    @inline(__always) func index(_ row: Int, _ column: Int) -> Int { (row + 1) * stride + column + 1 }
    func index(_ point: GridPoint) -> Int { index(point.row, point.column) }
    func point(_ index: Int) -> GridPoint { GridPoint(index / stride - 1, index % stride - 1) }

    /// Monta a posição, pondo as pedras uma a uma.
    func load(_ board: GoBoard, turn: GoColor) {
        for point in board.size.points { if let stone = board.color(at: point) { put(index(point), stone.rawValue) } }
        self.turn = turn.rawValue
        (ko, last, beforeLast) = (0, 0, 0)
    }

    func setLast(_ point: GridPoint?) { last = point.map { index($0) } ?? 0 }

    // MARK: Listas e grupos

    private func addEmpty(_ p: Int) {
        color[p] = Self.empty
        empties[emptyCount] = Int32(p)
        emptySlot[p] = Int32(emptyCount)
        emptyCount += 1
    }

    private func removeEmpty(_ p: Int) {
        emptyCount -= 1
        let moved = empties[emptyCount], slot = emptySlot[p]
        empties[Int(slot)] = moved
        emptySlot[Int(moved)] = slot
    }

    @inline(__always) func forNeighbors(_ p: Int, _ body: (Int) -> Void) {
        body(p - stride)
        body(p - 1)
        body(p + 1)
        body(p + stride)
    }

    @inline(__always) func chain(_ p: Int) -> Int { Int(head[p]) }
    @inline(__always) func isStone(_ p: Int) -> Bool { color[p] == 1 || color[p] == 2 }

    /// O grupo só tem uma liberdade.
    @inline(__always) func inAtari(_ chain: Int) -> Bool {
        let count = Int(libertyCount[chain]), sum = Int(libertySum[chain])
        return count * Int(libertySquares[chain]) == sum * sum
    }

    /// Só vale se `inAtari`.
    @inline(__always) func lastLiberty(_ chain: Int) -> Int { Int(libertySum[chain]) / Int(libertyCount[chain]) }

    @inline(__always) func forStones(_ chain: Int, _ body: (Int) -> Void) {
        var stone = chain
        repeat {
            body(stone)
            stone = Int(nextStone[stone])
        } while stone != chain
    }

    func size(_ chain: Int) -> Int {
        var count = 0
        forStones(chain) { _ in count += 1 }
        return count
    }

    /// Liberdades distintas, contando até `limit`.
    func liberties(_ chain: Int, limit: Int) -> Int {
        var found: (Int, Int, Int, Int) = (0, 0, 0, 0), count = 0
        var stone = chain
        repeat {
            for near in FourPoints(stone - stride, stone - 1, stone + 1, stone + stride) where color[near] == Self.empty {
                if near == found.0 || near == found.1 || near == found.2 || near == found.3 { continue }
                switch count {
                case 0: found.0 = near
                case 1: found.1 = near
                case 2: found.2 = near
                default: found.3 = near
                }
                count += 1
                if count >= min(limit, 4) { return count }
            }
            stone = Int(nextStone[stone])
        } while stone != chain
        return count
    }

    // MARK: Jogar

    /// Uma jogada que não é suicídio nem retoma o ko. A repetição mais longa fica com `GoState`.
    @inline(__always) func isLegal(_ p: Int, _ c: UInt8) -> Bool {
        guard color[p] == Self.empty, p != ko else { return false }
        var isLegal = false
        forNeighbors(p) { near in
            let kind = color[near]
            if kind == Self.empty { isLegal = true
            } else if kind != Self.border, (kind == c) != inAtari(Int(head[near])) { isLegal = true }
        }
        return isLegal
    }

    /// Um olho que não se deve preencher.
    @inline(__always) func isEye(_ p: Int, _ c: UInt8) -> Bool {
        var isClosed = true
        forNeighbors(p) { near in if color[near] != c && color[near] != Self.border { isClosed = false } }
        guard isClosed else { return false }
        var enemies = 0, walls = 0
        for near in FourPoints(p - stride - 1, p - stride + 1, p + stride - 1, p + stride + 1) {
            if color[near] == 3 - c { enemies += 1 } else if color[near] == Self.border { walls += 1 }
        }
        return walls > 0 ? enemies == 0 : enemies < 2
    }

    private func addLiberty(_ chain: Int, _ p: Int) {
        libertyCount[chain] += 1
        libertySum[chain] += Int32(p)
        libertySquares[chain] += Int32(p * p)
    }

    private func removeLiberty(_ chain: Int, _ p: Int) {
        libertyCount[chain] -= 1
        libertySum[chain] -= Int32(p)
        libertySquares[chain] -= Int32(p * p)
    }

    /// Põe a pedra e devolve quantas capturou.
    @discardableResult private func put(_ p: Int, _ c: UInt8) -> Int {
        removeEmpty(p)
        color[p] = c
        head[p] = Int32(p)
        nextStone[p] = Int32(p)
        (libertyCount[p], libertySum[p], libertySquares[p]) = (0, 0, 0)
        forNeighbors(p) { near in
            if color[near] == Self.empty { addLiberty(p, near) } else if isStone(near) { removeLiberty(Int(head[near]), p) }
        }
        forNeighbors(p) { near in if color[near] == c, head[near] != head[p] { join(Int(head[near]), Int(head[p])) } }
        var captured = 0
        forNeighbors(p) { near in
            if color[near] == 3 - c, libertyCount[Int(head[near])] == 0 { captured += remove(Int(head[near])) }
        }
        return captured
    }

    private func join(_ a: Int, _ b: Int) {
        // `b` é o grupo da pedra nova; troca-se o rótulo dele, em geral o menor.
        libertyCount[a] += libertyCount[b]
        libertySum[a] += libertySum[b]
        libertySquares[a] += libertySquares[b]
        forStones(b) { head[$0] = Int32(a) }
        swap(&nextStone[a], &nextStone[b])
    }

    private func remove(_ chain: Int) -> Int {
        var count = 0, stone = chain
        // Primeiro esvazia, depois devolve as liberdades aos vizinhos.
        repeat {
            addEmpty(stone)
            count += 1
            stone = Int(nextStone[stone])
        } while stone != chain
        repeat {
            forNeighbors(stone) { near in if isStone(near) { addLiberty(Int(head[near]), stone) } }
            stone = Int(nextStone[stone])
        } while stone != chain
        return count
    }

    /// Joga uma casa legal, ou passa com zero.
    func play(_ p: Int) {
        (beforeLast, last, ko) = (last, p, 0)
        if p != 0 {
            let emptyBefore = emptyCount
            let captured = put(p, turn)
            if captured == 1, libertyCount[p] == 1, head[p] == Int32(p), nextStone[p] == Int32(p) {
                ko = Int(libertySum[p])
            }
            assert(emptyCount == emptyBefore - 1 + captured)
        }
        turn = 3 - turn
    }

    // MARK: Leitura

    /// Deixaria o próprio grupo com uma liberdade só, sem capturar nada.
    func isSelfAtari(_ p: Int, _ c: UInt8) -> Bool {
        var open = (0, 0), count = 0
        func add(_ q: Int) {
            guard q != p, q != open.0, q != open.1 else { return }
            if count == 0 { open.0 = q } else { open.1 = q }
            count += 1
        }
        var captures = false
        for near in FourPoints(p - stride, p - 1, p + 1, p + stride) where count < 2 && !captures {
            if color[near] == Self.empty { add(near)
            } else if color[near] == 3 - c { captures = inAtari(Int(head[near]))
            } else if color[near] == c {
                let chain = Int(head[near])
                var stone = chain
                repeat {
                    for q in FourPoints(stone - stride, stone - 1, stone + 1, stone + stride) where color[q] == Self.empty && count < 2 { add(q) }
                    stone = Int(nextStone[stone])
                } while stone != chain && count < 2
            }
        }
        return !captures && count < 2
    }

    /// As oito casas em volta, dois bits cada.
    @inline(__always) func surroundings(_ p: Int) -> Int {
        let up = p - stride, down = p + stride
        var code = Int(color[up - 1]) | Int(color[up]) << 2 | Int(color[up + 1]) << 4 | Int(color[p - 1]) << 6
        code |= Int(color[p + 1]) << 8 | Int(color[down - 1]) << 10 | Int(color[down]) << 12 | Int(color[down + 1]) << 14
        return code
    }

    /// Pontos das pretas menos os das brancas, com tudo jogado até só sobrarem olhos.
    func areaDifference() -> Int {
        var sum = 0
        for row in 0..<side {
            for column in 0..<side {
                let owner = owner(index(row, column))
                sum += owner == 1 ? 1 : owner == 2 ? -1 : 0
            }
        }
        return sum
    }

    @inline(__always) func owner(_ p: Int) -> UInt8 {
        if color[p] != Self.empty { return color[p] }
        var seen: UInt8 = 0
        forNeighbors(p) { near in if color[near] != Self.border { seen |= color[near] } }
        return seen == 3 ? 0 : seen
    }
}

/// Quatro casas, sem alocar uma lista.
struct FourPoints: Sequence, IteratorProtocol {
    private var a: Int, b: Int, c: Int, d: Int, left = 4
    @inline(__always) init(_ a: Int, _ b: Int, _ c: Int, _ d: Int) { (self.a, self.b, self.c, self.d) = (a, b, c, d) }
    @inline(__always) mutating func next() -> Int? {
        guard left > 0 else { return nil }
        left -= 1
        let value = a
        (a, b, c) = (b, c, d)
        return value
    }
}
