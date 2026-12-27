import LatinKit
import SuiteCore

/// Compara uma casa com a da direita ou com a de baixo.
public enum UnequalSign: Sendable {
    /// A casa tem o menor dos dois números.
    case less
    /// A casa tem o maior dos dois números.
    case greater

    public func holds(_ first: Int, _ second: Int) -> Bool { self == .less ? first < second : first > second }
}

/// O enunciado: os números já impressos e os sinais entre casas vizinhas.
public struct UnequalBoard: Hashable, Sendable {
    public static let sides = 3...8

    public let side: Int
    /// Linha por linha. 0 é casa vazia.
    public let givens: [Int]
    /// Primeiro os sinais entre uma casa e a da direita, depois entre uma casa e a de baixo; `side * (side - 1)` de cada.
    public let signs: [UnequalSign?]

    public init?(side: Int, givens: [Int]? = nil, signs: [UnequalSign?]) {
        let givens = givens ?? Array(repeating: 0, count: side * side)
        guard Self.sides.contains(side), givens.count == side * side, givens.allSatisfy({ (0...side).contains($0) }),
              signs.count == Self.signCount(side: side)
        else { return nil }
        self.side = side
        self.givens = givens
        self.signs = signs
    }

    public static func signCount(side: Int) -> Int { side * (side - 1) * 2 }

    /// As duas casas que o sinal compara: a da esquerda ou de cima vem primeiro.
    public static func cells(ofSign index: Int, side: Int) -> (first: Int, second: Int) {
        let across = side * (side - 1)
        guard index < across else { return (index - across, index - across + side) }
        let first = index / (side - 1) * side + index % (side - 1)
        return (first, first + 1)
    }

    public func cells(ofSign index: Int) -> (first: Int, second: Int) { Self.cells(ofSign: index, side: side) }

    /// O mesmo enunciado para o raciocínio de quadrado latino, e o sinal de cada exigência.
    var puzzle: (LatinPuzzle, signIndices: [Int]) {
        let indices = signs.indices.filter { signs[$0] != nil }
        return (LatinPuzzle(side: side, givens: givens, clues: indices.map { index in
            let sign = signs[index]!, (first, second) = cells(ofSign: index)
            // Põe a casa do número menor na frente.
            return LatinClue(cells: sign == .less ? [first, second] : [second, first], support: orderedSupport)
        }), indices)
    }
}

/// O que duas casas podem ter se a primeira é menor que a segunda, ou `nil` se é impossível.
func orderedSupport(_ sets: [DigitSet]) -> [DigitSet]? {
    guard let lowest = sets[0].digits.first, let highest = sets[1].digits.last, lowest < highest else { return nil }
    return [
        DigitSet(rawValue: sets[0].rawValue & (1 << UInt16(highest) - 1)),
        DigitSet(rawValue: sets[1].rawValue & ~(1 << UInt16(lowest + 1) - 1)),
    ]
}

// MARK: Texto

extension UnequalBoard {
    /// `side * 2 - 1` linhas. Os números ficam nas posições pares, com `.` no vazio; entre eles, `<`, `>`, `^` (o de cima
    /// é menor), `v` (o de cima é maior) ou espaço.
    public init?(rows: [String]) {
        let length = rows.count, side = (length + 1) / 2
        let grid = rows.map(Array.init)
        guard length % 2 == 1, Self.sides.contains(side), grid.allSatisfy({ $0.count == length }) else { return nil }
        var givens: [Int] = [], across: [UnequalSign?] = [], down: [UnequalSign?] = []
        for (row, line) in grid.enumerated() {
            for (column, symbol) in line.enumerated() {
                switch (row % 2, column % 2, symbol) {
                case (0, 0, "."): givens.append(0)
                case (0, 0, "1"..."9"): givens.append(symbol.wholeNumberValue!)
                case (0, 1, " "): across.append(nil)
                case (0, 1, "<"): across.append(.less)
                case (0, 1, ">"): across.append(.greater)
                case (1, 0, " "): down.append(nil)
                case (1, 0, "^"): down.append(.less)
                case (1, 0, "v"): down.append(.greater)
                case (1, 1, " "): break
                default: return nil
                }
            }
        }
        self.init(side: side, givens: givens, signs: across + down)
    }

    public var rows: [String] {
        let length = side * 2 - 1
        var grid = (0..<length).map { row in (0..<length).map { row % 2 == 0 && $0 % 2 == 0 ? "." : " " } }
        for (cell, digit) in givens.enumerated() where digit != 0 { grid[cell / side * 2][cell % side * 2] = String(digit) }
        for (index, sign) in signs.enumerated() {
            guard let sign else { continue }
            let (first, second) = cells(ofSign: index)
            if second == first + 1 {
                grid[first / side * 2][first % side * 2 + 1] = sign == .less ? "<" : ">"
            } else {
                grid[first / side * 2 + 1][first % side * 2] = sign == .less ? "^" : "v"
            }
        }
        return grid.map { $0.joined() }
    }
}

extension UnequalBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = UnequalBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Enunciado de Desigualdades inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
