import LatinKit
import SuiteCore

/// De onde se olha para a cidade.
public enum TowersEdge: Int, CaseIterable, Codable, Sendable {
    case top, bottom, left, right
}

/// O enunciado: quantas torres se veem de cada ponto da borda e as alturas já impressas.
public struct TowersBoard: Hashable, Sendable {
    public static let sides = 3...9

    public let side: Int
    /// Linha por linha. 0 é casa vazia.
    public let givens: [Int]
    /// `side` pistas por borda, na ordem de `TowersEdge`; cada borda vai de cima para baixo ou da esquerda para a direita.
    public let clues: [Int?]

    public init?(side: Int, givens: [Int]? = nil, clues: [Int?]) {
        let givens = givens ?? Array(repeating: 0, count: side * side)
        guard Self.sides.contains(side), givens.count == side * side, clues.count == side * 4,
              givens.allSatisfy({ (0...side).contains($0) }),
              clues.allSatisfy({ $0.map((1...side).contains) ?? true })
        else { return nil }
        self.side = side
        self.givens = givens
        self.clues = clues
    }

    public func clueIndex(_ edge: TowersEdge, _ position: Int) -> Int { edge.rawValue * side + position }

    public func place(ofClue index: Int) -> (edge: TowersEdge, position: Int) {
        (TowersEdge(rawValue: index / side)!, index % side)
    }

    /// As casas que se olham a partir da pista, da mais próxima à mais distante.
    public func sightline(ofClue index: Int) -> [Int] {
        let (edge, position) = place(ofClue: index)
        return switch edge {
        case .top: (0..<side).map { $0 * side + position }
        case .bottom: (0..<side).reversed().map { $0 * side + position }
        case .left: (0..<side).map { position * side + $0 }
        case .right: (0..<side).reversed().map { position * side + $0 }
        }
    }

    /// Quantas torres se veem: cada uma mais alta que todas as da frente.
    public static func visibleCount(_ heights: [Int]) -> Int {
        var (tallest, count) = (0, 0)
        for height in heights where height > tallest { (tallest, count) = (height, count + 1) }
        return count
    }

    /// O mesmo enunciado para o raciocínio de quadrado latino, e a pista da borda de cada exigência.
    var puzzle: (LatinPuzzle, clueIndices: [Int]) {
        let indices = clues.indices.filter { clues[$0] != nil }
        return (LatinPuzzle(side: side, givens: givens, clues: indices.map { index in
            let count = clues[index]!
            return LatinClue(cells: sightline(ofClue: index)) { skylineSupport($0, visible: count) }
        }), indices)
    }
}

// MARK: Texto

extension TowersBoard {
    /// `side + 2` linhas: as pistas ficam em volta das alturas, `.` é vazio e os cantos são ignorados.
    public init?(rows: [String]) {
        let side = rows.count - 2
        guard Self.sides.contains(side), rows.allSatisfy({ $0.count == side + 2 }) else { return nil }
        var grid: [[Int?]] = []
        for row in rows {
            var numbers: [Int?] = []
            for character in row {
                if character == "." { numbers.append(nil) } else if let digit = character.wholeNumberValue { numbers.append(digit) } else { return nil }
            }
            grid.append(numbers)
        }
        let inside = 1...side
        self.init(
            side: side,
            givens: inside.flatMap { row in inside.map { grid[row][$0] ?? 0 } },
            clues: inside.map { grid[0][$0] } + inside.map { grid[side + 1][$0] }
                + inside.map { grid[$0][0] } + inside.map { grid[$0][side + 1] })
    }

    public var rows: [String] {
        func text(_ number: Int?) -> String { number.map(String.init) ?? "." }
        func border(_ edge: TowersEdge) -> String {
            "." + (0..<side).map { text(clues[clueIndex(edge, $0)]) }.joined() + "."
        }
        return [border(.top)] + (0..<side).map { row in
            text(clues[clueIndex(.left, row)])
                + (0..<side).map { text(givens[row * side + $0] == 0 ? nil : givens[row * side + $0]) }.joined()
                + text(clues[clueIndex(.right, row)])
        } + [border(.bottom)]
    }
}

extension TowersBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = TowersBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Enunciado de Torres inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
