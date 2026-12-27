import SearchKit
import SuiteCore

public enum FourColor: UInt8, CaseIterable, Codable, Hashable, Sendable {
    /// Começa.
    case green
    case orange

    public var opposite: FourColor { self == .green ? .orange : .green }
    public var name: String { self == .green ? "Verdes" : "Laranjas" }
    public var seat: Seat { Seat(Int(rawValue)) }
}

public enum FourMove: Codable, Hashable, Sendable {
    /// Solta uma peça na coluna.
    case drop(Int)
    /// Tira a própria peça de baixo da coluna, e as de cima descem.
    case pop(Int)

    public var column: Int {
        switch self {
        case .drop(let column), .pop(let column): column
        }
    }
}

/// Tamanho do quadro. Com uma linha de folga por coluna, todos cabem em 64 bits.
public enum FourBoardSize: String, CaseIterable, Codable, Hashable, Sendable {
    case classic, large, wide

    public var columns: Int {
        switch self {
        case .classic: 7
        case .large: 8
        case .wide: 9
        }
    }

    public var rows: Int { self == .large ? 7 : 6 }
}

/// O quadro em dois mapas de bits. A casa `coluna * (linhas + 1) + altura` fica no bit de mesmo número, com a altura
/// contada de baixo. O bit que sobra no alto de cada coluna fica sempre vazio e impede que uma linha dê a volta.
public struct FourPosition: Hashable, Sendable {
    public private(set) var green: UInt64 = 0
    public private(set) var orange: UInt64 = 0
    public private(set) var colorToMove: FourColor = .green
    public let board: FourBoardSize
    /// Quantas peças seguidas formam a linha.
    public let goal: Int
    /// Vale tirar a própria peça de baixo.
    public let allowsPop: Bool
    /// Quem forma a linha perde.
    public let lineLoses: Bool
    /// Lances jogados.
    public private(set) var plies = 0

    public init(board: FourBoardSize = .classic, goal: Int = 4, allowsPop: Bool = false, lineLoses: Bool = false) {
        self.board = board
        self.goal = goal
        self.allowsPop = allowsPop
        self.lineLoses = lineLoses
    }

    public var columns: Int { board.columns }
    public var rows: Int { board.rows }
    public var size: GridSize { GridSize(rows: rows, columns: columns) }

    /// A mesma posição com a vez de outra cor. Serve para montar posições.
    func with(colorToMove: FourColor, plies: Int? = nil) -> FourPosition {
        var copy = self
        copy.colorToMove = colorToMove
        if let plies { copy.plies = plies }
        return copy
    }

    // MARK: Bits

    @inline(__always) private var stride: Int { board.rows + 1 }
    @inline(__always) private var column0: UInt64 { (1 << UInt64(board.rows)) - 1 }
    /// Todas as casas, sem os bits de folga.
    @inline(__always) private var area: UInt64 { bottoms * column0 }
    /// A casa de baixo de cada coluna.
    @inline(__always) private var bottoms: UInt64 {
        switch board {
        case .classic: 0x0000_0408_1020_4081
        case .large: 0x0101_0101_0101_0101
        case .wide: 0x0102_0408_1020_4081
        }
    }
    @inline(__always) var own: UInt64 { colorToMove == .green ? green : orange }
    @inline(__always) var enemy: UInt64 { colorToMove == .green ? orange : green }
    @inline(__always) private var filled: UInt64 { green | orange }
    /// Onde cairia a próxima peça de cada coluna que não está cheia.
    @inline(__always) private var landings: UInt64 { (filled + bottoms) & area }

    @inline(__always) private func bit(column: Int, height: Int) -> UInt64 { 1 << UInt64(column * stride + height) }

    /// Começos de linhas completas, em uma direção.
    @inline(__always) private func runs(_ stones: UInt64, _ step: Int) -> UInt64 {
        let pairs = stones & (stones >> UInt64(step))
        let fours = pairs & (pairs >> UInt64(2 * step))
        return goal == 4 ? fours : fours & (stones >> UInt64(4 * step))
    }

    @inline(__always) private func hasLine(_ stones: UInt64) -> Bool {
        (runs(stones, 1) | runs(stones, stride) | runs(stones, stride + 1) | runs(stones, stride - 1)) != 0
    }

    /// Dono da linha formada. Se tirar uma peça formou linhas dos dois lados, vale a de quem jogou.
    public var lineOwner: FourColor? {
        if hasLine(enemy) { return colorToMove.opposite }
        return allowsPop && hasLine(own) ? colorToMove : nil
    }

    /// As casas das linhas formadas pelo dono.
    public var linePoints: Set<GridPoint> {
        guard let owner = lineOwner else { return [] }
        let stones = owner == .green ? green : orange
        var cells: UInt64 = 0
        for step in [1, stride, stride + 1, stride - 1] {
            let starts = runs(stones, step)
            for index in 0..<goal { cells |= starts << UInt64(index * step) }
        }
        return Set(size.points.filter { cells & bit(column: $0.column, height: rows - 1 - $0.row) != 0 })
    }

    // MARK: Consulta

    /// `point` conta as linhas de cima para baixo, como na tela.
    public func color(at point: GridPoint) -> FourColor? {
        guard size.contains(point) else { return nil }
        let bit = bit(column: point.column, height: rows - 1 - point.row)
        return green & bit != 0 ? .green : orange & bit != 0 ? .orange : nil
    }

    public func height(of column: Int) -> Int {
        ((filled >> UInt64(column * stride)) & column0).nonzeroBitCount
    }

    public func isLegal(_ move: FourMove) -> Bool {
        guard (0..<columns).contains(move.column), lineOwner == nil else { return false }
        switch move {
        case .drop(let column): return height(of: column) < rows
        case .pop(let column): return allowsPop && own & bit(column: column, height: 0) != 0
        }
    }

    public var legalMoves: [FourMove] {
        (0..<columns).flatMap { [FourMove.drop($0), .pop($0)] }.filter(isLegal)
    }

    /// Joga sem conferir se é legal.
    @inline(__always) func playing(_ move: FourMove) -> FourPosition {
        var next = self
        switch move {
        case .drop(let column):
            let stone = landings & (column0 << UInt64(column * stride))
            if colorToMove == .green { next.green |= stone } else { next.orange |= stone }
        case .pop(let column):
            let whole = column0 << UInt64(column * stride)
            next.green = green & ~whole | ((green & whole) >> 1) & whole
            next.orange = orange & ~whole | ((orange & whole) >> 1) & whole
        }
        next.colorToMove = colorToMove.opposite
        next.plies += 1
        return next
    }
}

// MARK: Busca

extension FourPosition: SearchPosition {
    public typealias Move = FourMove

    public var key: UInt64 { mixKey(mixKey(UInt64(colorToMove.rawValue), green), orange) }
    /// Só tirando peças uma posição volta a aparecer.
    public var reversiblePlies: Int { allowsPop ? plies : 0 }
    public var isDrawnByCount: Bool { false }
    /// As jogadas ruidosas são sempre obrigatórias: ganhar agora ou fechar a linha do adversário.
    public var mustPlayNoisy: Bool { true }

    public func generateMoves(into moves: inout [FourMove], noisyOnly: Bool) {
        guard lineOwner == nil else { return }
        if !lineLoses {
            let open = landings
            let wins = completions(own) & open
            if wins != 0 { return moves.append(drop(wins)) }
            if !allowsPop {
                // Com duas ameaças não há defesa, mas fechar uma delas adia a derrota.
                let blocks = completions(enemy) & open
                if blocks != 0 { return moves.append(drop(blocks)) }
            }
        }
        if noisyOnly { return }
        // Do centro para as bordas: as colunas do meio entram em mais linhas.
        let middle = columns / 2
        for index in 0..<columns {
            let column = middle + (index % 2 == 0 ? index / 2 : -(index + 1) / 2)
            if height(of: column) < rows { moves.append(.drop(column)) }
        }
        if allowsPop {
            for column in 0..<columns where own & bit(column: column, height: 0) != 0 { moves.append(.pop(column)) }
        }
    }

    @inline(__always) private func drop(_ bits: UInt64) -> FourMove { .drop(bits.trailingZeroBitCount / stride) }

    public func applying(_ move: FourMove) -> FourPosition { playing(move) }

    public func isQuiet(_ move: FourMove) -> Bool { true }
    public static var historySize: Int { 2 * (64 + 9) }
    public func historyIndex(_ move: FourMove) -> Int {
        let side = Int(colorToMove.rawValue) * 73
        switch move {
        case .drop(let column): return side + column * stride + height(of: column)
        case .pop(let column): return side + 64 + column
        }
    }

    /// Quem ganhou uma posição com linha formada.
    var winner: FourColor? { lineOwner.map { lineLoses ? $0.opposite : $0 } }

    public var scoreWithoutMoves: Int {
        winner.map { $0 == colorToMove ? SearchScore.win : -SearchScore.win } ?? 0
    }

    /// Casas vazias em que uma peça de `stones` fecharia uma linha, agora ou mais tarde.
    @inline(__always) func completions(_ stones: UInt64) -> UInt64 {
        let vacant = area & ~filled
        var result: UInt64 = 0
        for step in [1, stride, stride + 1, stride - 1] {
            for missing in 0..<goal {
                var starts = ~UInt64(0)
                for index in 0..<goal { starts &= (index == missing ? vacant : stones) >> UInt64(index * step) }
                result |= starts << UInt64(missing * step)
            }
        }
        return result
    }

    /// Soma das peças em cada linha que o adversário ainda não estragou.
    @inline(__always) private func reach(_ stones: UInt64, _ rival: UInt64) -> Int {
        let free = area & ~rival
        var total = 0
        for step in [1, stride, stride + 1, stride - 1] {
            var starts = free
            for index in 1..<goal { starts &= free >> UInt64(index * step) }
            for index in 0..<goal { total += ((starts << UInt64(index * step)) & stones).nonzeroBitCount }
        }
        return total
    }

    /// No fim da partida quem começou acaba pondo peças nas alturas ímpares e o outro nas pares, então uma ameaça na
    /// altura certa costuma decidir.
    @inline(__always) private func threatValue(_ threats: UInt64, _ color: FourColor) -> Int {
        guard threats != 0 else { return 0 }
        let odd = color == .green ? 0x1555 as UInt64 : 0x2AAA
        var good: UInt64 = 0
        for column in 0..<columns { good |= (odd & column0) << UInt64(column * stride) }
        return threats.nonzeroBitCount * 24 + (threats & good).nonzeroBitCount * 26
    }

    public var evaluation: Int {
        if let winner { return (winner == colorToMove ? 1 : -1) * (SearchScore.decisive - 1) }
        if filled == area, !allowsPop { return 0 }
        let score = 2 * (reach(own, enemy) - reach(enemy, own))
            + threatValue(completions(own), colorToMove) - threatValue(completions(enemy), colorToMove.opposite)
        return lineLoses ? -score : score + 6
    }
}
