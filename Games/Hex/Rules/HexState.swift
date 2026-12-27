import SuiteCore

/// As duas cores. A cor também diz o lugar, a ordem e as bordas, e nunca muda durante a partida.
public enum HexColor: UInt8, CaseIterable, Codable, Hashable, Sendable {
    /// Joga primeiro e liga a borda de cima à de baixo.
    case red = 1
    /// Joga depois e liga a borda da esquerda à da direita.
    case blue = 2

    public var opposite: HexColor { self == .red ? .blue : .red }
    public var seat: Seat { Seat(self == .red ? 0 : 1) }
    public var name: String { self == .red ? "Vermelho" : "Azul" }

    public init?(seat: Seat) {
        switch seat.index {
        case 0: self = .red
        case 1: self = .blue
        default: return nil
        }
    }
}

public enum HexMove: Codable, Hashable, Sendable {
    /// Coloca uma pedra da cor da vez em uma casa vazia.
    case place(GridPoint)
    /// Só na primeira jogada do Azul: a pedra vermelha vira azul, espelhada pela diagonal do tabuleiro.
    case swap
}

/// Tabuleiro em losango. A casa `(linha, coluna)` toca `(linha, coluna ± 1)`, `(linha ± 1, coluna)`,
/// `(linha - 1, coluna + 1)` e `(linha + 1, coluna - 1)`: cada linha fica meia casa à direita da anterior.
///
/// Espelhar pela diagonal troca linha por coluna, e portanto troca as bordas de uma cor pelas da outra.
/// Por isso a pedra espelhada vale para o Azul exatamente o que valia para o Vermelho.
public struct HexBoard: Hashable, Sendable {
    public let side: Int
    private var stones: [HexColor?]

    public init(side: Int) {
        self.side = side
        stones = Array(repeating: nil, count: side * side)
    }

    public var size: GridSize { GridSize(rows: side, columns: side) }

    public internal(set) subscript(_ point: GridPoint) -> HexColor? {
        get { stones[size.index(point)] }
        set { stones[size.index(point)] = newValue }
    }

    public var emptyPoints: [GridPoint] { size.points.filter { self[$0] == nil } }
    public var stoneCount: Int { stones.count { $0 != nil } }

    /// Vizinhas em volta da casa, em ordem circular.
    public func neighbors(of point: GridPoint) -> [GridPoint] {
        let steps = [(-1, 0), (-1, 1), (0, 1), (1, 0), (1, -1), (0, -1)]
        return steps.map { GridPoint(point.row + $0.0, point.column + $0.1) }.filter(size.contains)
    }

    /// O caminho mais curto de pedras de `color` que liga as duas bordas dela, ou `nil` se não há ligação.
    public func connection(of color: HexColor) -> [GridPoint]? {
        func reach(_ point: GridPoint) -> Int { color == .red ? point.row : point.column }
        var queue = size.points.filter { self[$0] == color && reach($0) == 0 }
        var previous: [GridPoint: GridPoint] = [:]
        var seen = Set(queue)
        var next = 0
        while next < queue.count {
            let point = queue[next]
            next += 1
            if reach(point) == side - 1 {
                var path = [point]
                while let step = previous[path[path.count - 1]] { path.append(step) }
                return path.reversed()
            }
            for neighbor in neighbors(of: point) where self[neighbor] == color && seen.insert(neighbor).inserted {
                previous[neighbor] = point
                queue.append(neighbor)
            }
        }
        return nil
    }
}

extension GridPoint {
    /// Notação usual do Hex: a letra é a coluna e o número é a linha, como em "c4".
    public var hexName: String {
        "\(Character(UnicodeScalar(UInt8(97 + column))))\(row + 1)"
    }

    /// A casa do outro lado da diagonal, onde a pedra trocada aparece.
    public var hexMirror: GridPoint { GridPoint(column, row) }
}

public struct HexState: Codable, Hashable, Sendable {
    public private(set) var board: HexBoard
    public let opponent: Opponent
    /// Cor da pessoa contra o computador, já sorteada. Entre duas pessoas é sempre a vermelha.
    public internal(set) var humanColor: HexColor
    /// Se esta partida permite a troca.
    public let allowsSwap: Bool
    /// Jogadas feitas, contando a troca. Pode ser um a mais que o número de pedras.
    public private(set) var moveCount: Int
    public private(set) var hasSwapped: Bool
    /// A última pedra a aparecer no tabuleiro.
    public private(set) var lastStone: GridPoint?
    public private(set) var winner: HexColor?

    init(side: Int, allowsSwap: Bool, opponent: Opponent, humanColor: HexColor) {
        board = HexBoard(side: side)
        self.opponent = opponent
        self.humanColor = humanColor
        self.allowsSwap = allowsSwap
        moveCount = 0
        hasSwapped = false
    }

    public var colorToMove: HexColor { moveCount % 2 == 0 ? .red : .blue }

    /// O lugar do computador, ou `nil` numa partida entre duas pessoas.
    public var computerSeat: Seat? { opponent.level == nil ? nil : humanColor.opposite.seat }

    /// Depende do número de jogadas e não do número de pedras: depois da troca também há uma pedra só.
    public var canSwap: Bool { allowsSwap && moveCount == 1 && winner == nil }

    public var legalMoves: [HexMove] {
        winner == nil ? board.emptyPoints.map(HexMove.place) + (canSwap ? [.swap] : []) : []
    }

    func applying(_ move: HexMove) -> HexState? {
        guard winner == nil else { return nil }
        var next = self
        switch move {
        case .place(let point):
            guard board.size.contains(point), board[point] == nil else { return nil }
            next.board[point] = colorToMove
            next.lastStone = point
        case .swap:
            guard canSwap, let stone = lastStone else { return nil }
            next.board[stone] = nil
            next.board[stone.hexMirror] = .blue
            next.lastStone = stone.hexMirror
            next.hasSwapped = true
        }
        next.moveCount += 1
        // Só quem jogou pode ter fechado uma ligação.
        if next.board.connection(of: colorToMove) != nil { next.winner = colorToMove }
        return next
    }

    // MARK: Salvar

    private enum CodingKeys: CodingKey { case board, opponent, humanColor, allowsSwap, moveCount, hasSwapped, lastStone }

    /// O vencedor é recalculado, nunca lido do arquivo.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        board = try container.decode(HexBoard.self, forKey: .board)
        opponent = try container.decode(Opponent.self, forKey: .opponent)
        humanColor = try container.decode(HexColor.self, forKey: .humanColor)
        allowsSwap = try container.decode(Bool.self, forKey: .allowsSwap)
        moveCount = try container.decode(Int.self, forKey: .moveCount)
        hasSwapped = try container.decode(Bool.self, forKey: .hasSwapped)
        lastStone = try container.decodeIfPresent(GridPoint.self, forKey: .lastStone)
        guard HexRules.sides.contains(board.side), board.stoneCount == moveCount - (hasSwapped ? 1 : 0) else {
            throw DecodingError.dataCorruptedError(forKey: .board, in: container, debugDescription: "Posição impossível")
        }
        winner = HexColor.allCases.first { board.connection(of: $0) != nil }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board, forKey: .board)
        try container.encode(opponent, forKey: .opponent)
        try container.encode(humanColor, forKey: .humanColor)
        try container.encode(allowsSwap, forKey: .allowsSwap)
        try container.encode(moveCount, forKey: .moveCount)
        try container.encode(hasSwapped, forKey: .hasSwapped)
        try container.encodeIfPresent(lastStone, forKey: .lastStone)
    }
}

/// Uma linha de texto por linha do tabuleiro: `.` vazia, `R` vermelha, `B` azul. É também o formato salvo.
extension HexBoard: LosslessStringConvertible, Codable {
    public init?(_ description: String) {
        let rows = description.split(separator: "\n").map { $0.filter { $0 != " " } }
        guard !rows.isEmpty, rows.allSatisfy({ $0.count == rows.count }) else { return nil }
        self.init(side: rows.count)
        for (row, text) in rows.enumerated() {
            for (column, character) in text.enumerated() {
                switch character {
                case ".": break
                case "R": self[GridPoint(row, column)] = .red
                case "B": self[GridPoint(row, column)] = .blue
                default: return nil
                }
            }
        }
    }

    public var description: String {
        (0..<side).map { row in
            (0..<side).map { column in
                switch self[GridPoint(row, column)] {
                case nil: "."
                case .red: "R"
                case .blue: "B"
                }
            }.joined()
        }.joined(separator: "\n")
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = HexBoard(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro inválido")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
