import SearchKit
import SuiteCore

/// O que uma pedra faz em uma das quatro linhas que passam pela casa, do mais fraco ao mais forte.
enum GomokuRank {
    static let two: UInt8 = 1
    static let openTwo: UInt8 = 2
    static let three: UInt8 = 3
    /// Ameaça virar uma quatro aberta.
    static let openThree: UInt8 = 4
    /// Falta uma casa para cinco.
    static let four: UInt8 = 5
    /// Há mais de uma casa que completa cinco: não dá para impedir.
    static let openFour: UInt8 = 6
    static let five: UInt8 = 7
}

/// Tabelas calculadas uma vez para cada regra e nunca liberadas.
///
/// Uma linha é vista pelas cinco casas de cada lado da pedra, cada uma livre, da mesma cor ou fechada. São 3¹⁰ casos.
struct GomokuTables: @unchecked Sendable {
    /// O posto de cada caso.
    let ranks: UnsafeMutablePointer<UInt8>
    /// Dez bits lidos como dígitos de base três.
    let digits: UnsafeMutablePointer<UInt16>
    /// Casas fora do tabuleiro em cada uma das 88 linhas, com cinco de folga antes da primeira.
    let edges: UnsafeMutablePointer<UInt32>

    static let anyLength = GomokuTables(exactlyFive: false)
    static let exactlyFive = GomokuTables(exactlyFive: true)

    private init(exactlyFive: Bool) {
        let powers = (0..<10).reduce(into: [1]) { list, _ in list.append(list.last! * 3) }
        digits = .allocate(capacity: 1024)
        for bits in 0..<1024 {
            digits[bits] = UInt16((0..<10).reduce(0) { $0 + (bits >> $1 & 1) * powers[$1] })
        }

        let ranks = UnsafeMutablePointer<UInt8>.allocate(capacity: powers[10])
        self.ranks = ranks
        // Pôr uma pedra aumenta o índice, então de trás para frente as continuações já estão prontas.
        for index in (0..<powers[10]).reversed() {
            var line = (0..<10).map { index / powers[$0] % 3 }
            let free = line.indices.filter { line[$0] == 0 }
            line.insert(1, at: 5)
            var first = 5, last = 5
            while first > 0, line[first - 1] == 1 { first -= 1 }
            while last < 10, line[last + 1] == 1 { last += 1 }
            let length = last - first + 1
            if exactlyFive ? length == 5 : length >= 5 {
                ranks[index] = GomokuRank.five
                continue
            }
            let next = free.map { ranks[index + powers[$0]] }
            ranks[index] = switch (next.count { $0 == GomokuRank.five }, next.max() ?? 0) {
            case (2..., _): GomokuRank.openFour
            case (1, _): GomokuRank.four
            case (_, let best): best > 2 ? best - 2 : 0
            }
        }

        edges = .allocate(capacity: 88)
        edges.initialize(repeating: .max, count: 88)
        for row in 0..<15 {
            for column in 0..<15 {
                for direction in 0..<4 {
                    let (line, place) = Self.line(direction, row, column)
                    edges[line] &= ~(1 << UInt32(place + 5))
                }
            }
        }
    }

    /// A linha e o lugar nela de uma casa: horizontal, vertical e as duas diagonais.
    @inline(__always) static func line(_ direction: Int, _ row: Int, _ column: Int) -> (line: Int, place: Int) {
        switch direction {
        case 0: (row, column)
        case 1: (15 + column, row)
        case 2: (44 + row - column, column)
        default: (59 + row + column, column)
        }
    }
}

/// As 88 linhas de uma cor, um bit por casa.
private struct GomokuLines {
    var first: SIMD64<UInt16> = .zero
    var rest: SIMD32<UInt16> = .zero

    @inline(__always) mutating func place(_ row: Int, _ column: Int) {
        withUnsafeMutableBytes(of: &self) { bytes in
            let lines = bytes.assumingMemoryBound(to: UInt16.self)
            for direction in 0..<4 {
                let (line, place) = GomokuTables.line(direction, row, column)
                lines[line] |= 1 << UInt16(place)
            }
        }
    }
}

/// A posição para a busca. Ao nascer, olha todas as casas perto das pedras e já separa as jogadas que importam.
struct GomokuNode: SearchPosition, @unchecked Sendable {
    /// Fileira vezes quinze mais coluna.
    typealias Move = UInt8

    static let width = 14

    private let tables: GomokuTables
    /// Segue sequências de quatros até o fim quando a profundidade acaba.
    private let followsFours: Bool
    private var own = GomokuLines()
    private var other = GomokuLines()
    private(set) var key: UInt64 = 0
    /// Como as cores se alternam, as pedras sozinhas já dizem de quem é a vez.
    private var color: GomokuColor
    private var stones = 0
    /// Quatros seguidos no fim do caminho.
    private var fourRun = 0

    /// Quem acabou de jogar fez cinco.
    private(set) var isLost = false
    /// Só uma jogada faz sentido: vencer ou impedir a derrota imediata.
    private(set) var isForced = false
    private(set) var evaluation = 0
    private var list: SIMD16<UInt8> = .zero
    private(set) var listCount = 0
    private var fours: SIMD8<UInt8> = .zero
    private var fourCount = 0

    init(board: GomokuBoard, toMove color: GomokuColor, exactlyFive: Bool, followsFours: Bool = true) {
        tables = exactlyFive ? .exactlyFive : .anyLength
        self.followsFours = followsFours
        self.color = color
        for point in GomokuBoard.size.points {
            guard let stone = board.color(at: point) else { continue }
            if stone == color { own.place(point.row, point.column) } else { other.place(point.row, point.column) }
            key ^= Self.key(point.row * 15 + point.column, stone)
            stones += 1
        }
        scan()
    }

    @inline(__always) private static func key(_ cell: Int, _ color: GomokuColor) -> UInt64 {
        mixKey(UInt64(color.rawValue) + 1, UInt64(cell))
    }

    /// O posto de uma pedra de quem tem a vez, ou do adversário, em cada direção.
    func ranks(at point: GridPoint, forOpponent: Bool = false) -> [UInt8] {
        (0..<4).map { direction in
            let (line, place) = GomokuTables.line(direction, point.row, point.column)
            let mine = withUnsafeBytes(of: forOpponent ? other : own) { $0.assumingMemoryBound(to: UInt16.self)[line] }
            let theirs = withUnsafeBytes(of: forOpponent ? own : other) { $0.assumingMemoryBound(to: UInt16.self)[line] }
            let a = Self.window(UInt32(mine) << 5, place)
            let b = Self.window(UInt32(theirs) << 5 | tables.edges[line], place)
            return tables.ranks[Int(tables.digits[a]) + 2 * Int(tables.digits[b])]
        }
    }

    /// As cinco casas de cada lado, sem a do meio.
    @inline(__always) private static func window(_ line: UInt32, _ place: Int) -> Int {
        let bits = line >> UInt32(place)
        return Int(bits & 31 | bits >> 1 & 0x3E0)
    }

    // MARK: Busca

    var reversiblePlies: Int { 0 }
    var isDrawnByCount: Bool { false }
    var mustPlayNoisy: Bool { isForced }
    var scoreWithoutMoves: Int { isLost ? -SearchScore.win : 0 }

    func generateMoves(into moves: inout [UInt8], noisyOnly: Bool) {
        if noisyOnly, !isForced {
            guard followsFours, fourRun < 6 else { return }
            for index in 0..<fourCount { moves.append(fours[index]) }
            return
        }
        for index in 0..<listCount { moves.append(list[index]) }
    }

    func applying(_ move: UInt8) -> GomokuNode {
        let cell = Int(move), point = GridPoint(cell / 15, cell % 15)
        var next = self
        let best = isForced || fourCount > 0 ? ranks(at: point).max()! : 0
        next.fourRun = best >= GomokuRank.four ? fourRun + 1 : isForced ? fourRun : 0
        next.own.place(point.row, point.column)
        swap(&next.own, &next.other)
        next.stones += 1
        next.key ^= Self.key(cell, color)
        next.color = color.opposite
        next.isLost = best == GomokuRank.five
        next.isForced = false
        next.listCount = 0
        next.fourCount = 0
        if next.isLost {
            next.evaluation = 1 - SearchScore.decisive
        } else {
            next.scan()
        }
        return next
    }

    /// As primeiras da lista são as boas; o resto pode ser visto com menos profundidade.
    func isQuiet(_ move: UInt8) -> Bool { !isForced && move != list[0] && move != list[1] && move != list[2] }
    static var historySize: Int { 225 }
    func historyIndex(_ move: UInt8) -> Int { Int(move) }

    // MARK: Leitura do tabuleiro

    /// Quanto vale um posto para ordenar as jogadas.
    private static let order: SIMD8<Int32> = [0, 2, 8, 9, 42, 45, 500, 5000]
    /// Quanto vale um posto na avaliação.
    private static let worth: SIMD8<Int32> = [0, 1, 4, 5, 16, 14, 50, 50]

    private mutating func scan() {
        guard stones > 0 else {
            list[0] = UInt8(7 * 15 + 7)
            listCount = 1
            evaluation = 0
            return
        }
        let order = Self.order, worth = Self.worth, tables = tables
        withUnsafeBytes(of: own) { ownBytes in
            withUnsafeBytes(of: other) { otherBytes in
                let own = ownBytes.assumingMemoryBound(to: UInt16.self), other = otherBytes.assumingMemoryBound(to: UInt16.self)
                withUnsafeTemporaryAllocation(of: Int32.self, capacity: 225) { found in
                    var total = 0, ownSum: Int32 = 0, otherSum: Int32 = 0
                    var win = -1, open = -1, block = -1, blocks = 0, threats = 0
                    var ownDouble: Int32 = 0, otherDouble: Int32 = 0
                    for row in 0..<15 {
                        var near: UInt32 = 0
                        for line in max(0, row - 2)...min(14, row + 2) { near |= UInt32(own[line] | other[line]) }
                        near |= near << 1 | near << 2 | near >> 1 | near >> 2
                        near &= 0x7FFF & ~UInt32(own[row] | other[row])
                        while near != 0 {
                            let column = near.trailingZeroBitCount
                            near &= near - 1
                            let cell = row * 15 + column
                            var mine: Int32 = 0, theirs: Int32 = 0
                            var myFours = 0, theirFours = 0, myThrees = 0, theirThrees = 0
                            for direction in 0..<4 {
                                let (line, place) = GomokuTables.line(direction, row, column)
                                let a = Self.window(UInt32(own[line]) << 5, place), b = Self.window(UInt32(other[line]) << 5, place)
                                if a | b == 0 { continue }
                                let edge = Self.window(tables.edges[line], place)
                                let r = Int(tables.ranks[Int(tables.digits[a]) + 2 * Int(tables.digits[b | edge])])
                                let s = Int(tables.ranks[Int(tables.digits[b]) + 2 * Int(tables.digits[a | edge])])
                                mine += order[r]
                                theirs += order[s]
                                ownSum += worth[r]
                                otherSum += worth[s]
                                // Uma quatro aberta conta como duas: basta uma para vencer.
                                if r >= 5 { myFours += r - 4 } else if r == 4 { myThrees += 1 }
                                if s >= 5 { theirFours += s - 4 } else if s == 4 { theirThrees += 1 }
                                if r == 7 { win = cell }
                                if s == 7, block != cell {
                                    block = cell
                                    blocks += 1
                                }
                            }
                            if myFours >= 2 { open = cell }
                            if theirFours >= 2 { threats += 1 }
                            if myFours > 0, myThrees > 0 { mine += 300; ownDouble = 1500 } else if myThrees > 1 { mine += 150; ownDouble = max(ownDouble, 500) }
                            if theirFours > 0, theirThrees > 0 { theirs += 300; otherDouble = 400 } else if theirThrees > 1 { theirs += 150; otherDouble = max(otherDouble, 150) }
                            // O bit 8 marca as casas que respondem a uma ameaça, e o 9 as que fazem quatro.
                            let flags: Int32 = (myFours > 0 || theirFours > 0 ? 256 : 0) | (myFours > 0 ? 512 : 0)
                            found[total] = (mine * 5 / 4 + theirs) << 10 | flags | Int32(cell)
                            total += 1
                        }
                    }
                    // Sem casas perto o tabuleiro está cheio.
                    if win >= 0 { return force(win, evaluation: SearchScore.decisive - 1) }
                    if blocks > 0 { return force(block, evaluation: blocks > 1 ? 1 - SearchScore.decisive : Int(ownSum - otherSum)) }
                    if open >= 0 { return force(open, evaluation: SearchScore.decisive - 1) }

                    var score = Int(ownSum) * 5 / 4 - Int(otherSum) + 6
                    if threats == 0 { score += Int(ownDouble) } else { score -= 60 }
                    evaluation = max(-14_000, min(14_000, score - Int(otherDouble) / 2))
                    // Contra uma ameaça de quatro aberta só valem as casas que a desfazem e as que fazem quatro.
                    if threats > 0 {
                        var kept = 0
                        for index in 0..<total where found[index] & 256 != 0 {
                            found[kept] = found[index]
                            kept += 1
                        }
                        total = kept
                    }
                    let limit = min(total, Self.width)
                    for index in 0..<limit {
                        var best = index
                        for candidate in index + 1..<max(total, index + 1) where found[candidate] > found[best] { best = candidate }
                        found.swapAt(index, best)
                        let cell = UInt8(found[index] & 255)
                        list[index] = cell
                        if found[index] & 512 != 0, fourCount < 8 {
                            fours[fourCount] = cell
                            fourCount += 1
                        }
                    }
                    listCount = limit
                }
            }
        }
    }

    private mutating func force(_ cell: Int, evaluation: Int) {
        list[0] = UInt8(cell)
        listCount = 1
        isForced = true
        self.evaluation = evaluation
    }
}
