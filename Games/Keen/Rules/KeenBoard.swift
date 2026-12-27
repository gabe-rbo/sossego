import LatinKit
import SuiteCore

public enum KeenOperation: Character, CaseIterable, Sendable {
    case add = "+"
    /// O maior menos o menor.
    case subtract = "-"
    case multiply = "*"
    /// O maior dividido pelo menor, sem resto.
    case divide = "/"

    public var symbol: String {
        switch self {
        case .add: "+"
        case .subtract: "−"
        case .multiply: "×"
        case .divide: "÷"
        }
    }

    /// `nil` se a conta não existe com esses números.
    func result(_ digits: [Int]) -> Int? {
        switch self {
        case .add: return digits.reduce(0, +)
        case .multiply: return digits.reduce(1, *)
        case .subtract: return digits.count == 2 ? abs(digits[0] - digits[1]) : nil
        case .divide:
            guard digits.count == 2, let small = digits.min(), let large = digits.max(), small > 0 else { return nil }
            return large.isMultiple(of: small) ? large / small : nil
        }
    }
}

/// Casas vizinhas que dividem uma conta.
public struct KeenCage: Hashable, Sendable {
    /// Índices lineares, em ordem crescente. A primeira mostra a conta.
    public let cells: [Int]
    /// `nil` quando a casa está sozinha: o resultado é o próprio número.
    public let operation: KeenOperation?
    public let result: Int

    /// "12×", ou só "3" na casa sozinha.
    public var label: String { "\(result)\(operation?.symbol ?? "")" }

    func accepts(_ digits: [Int]) -> Bool {
        operation.map { $0.result(digits) == result } ?? (digits == [result])
    }
}

/// O enunciado: um quadrado dividido em cercados, cada um com a sua conta.
public struct KeenBoard: Hashable, Sendable {
    public static let sides = 3...7
    public static let largestCage = 5

    public let side: Int
    /// Na ordem da primeira casa de cada um.
    public let cages: [KeenCage]
    /// O cercado de cada casa.
    public let cageIndex: [Int]

    /// Recusa cercados que não cobrem o tabuleiro, que se sobrepõem, que não são um só pedaço ou de conta impossível.
    public init?(side: Int, cages: [KeenCage]) {
        guard Self.sides.contains(side) else { return nil }
        let cages = cages.sorted { ($0.cells.first ?? -1) < ($1.cells.first ?? -1) }
        var index = Array(repeating: -1, count: side * side)
        for (number, cage) in cages.enumerated() {
            guard (1...Self.largestCage).contains(cage.cells.count), cage.result >= 0, cage.cells == cage.cells.sorted(),
                  isConnected(cage.cells, side: side)
            else { return nil }
            switch cage.operation {
            case nil: guard cage.cells.count == 1 else { return nil }
            case .add, .multiply: guard cage.cells.count > 1 else { return nil }
            case .subtract, .divide: guard cage.cells.count == 2 else { return nil }
            }
            for cell in cage.cells {
                guard index.indices.contains(cell), index[cell] == -1 else { return nil }
                index[cell] = number
            }
        }
        guard !index.contains(-1) else { return nil }
        self.side = side
        self.cages = cages
        cageIndex = index
    }

    /// O mesmo enunciado para o raciocínio de quadrado latino. A exigência `i` é o cercado `i`.
    var puzzle: LatinPuzzle {
        LatinPuzzle(side: side, clues: cages.map { cage in
            LatinClue(cells: cage.cells) { [side] in cageSupport($0, cage: cage, side: side) }
        })
    }
}

/// Se as casas formam um só pedaço, ligado pelos lados.
func isConnected(_ cells: [Int], side: Int) -> Bool {
    guard let first = cells.first else { return false }
    var reached: Set = [first], queue = [first]
    while let cell = queue.popLast() {
        for next in neighbors(of: cell, side: side) where cells.contains(next) && reached.insert(next).inserted {
            queue.append(next)
        }
    }
    return reached.count == Set(cells).count
}

func neighbors(of cell: Int, side: Int) -> [Int] {
    var result: [Int] = []
    if cell >= side { result.append(cell - side) }
    if cell % side > 0 { result.append(cell - 1) }
    if cell % side < side - 1 { result.append(cell + 1) }
    if cell < side * (side - 1) { result.append(cell + side) }
    return result
}

/// Os números que cada casa do cercado tem em alguma forma de fazer a conta, sem repetir na mesma linha ou coluna,
/// ou `nil` se não há nenhuma.
func cageSupport(_ sets: [DigitSet], cage: KeenCage, side: Int) -> [DigitSet]? {
    let cells = cage.cells
    var support = Array(repeating: DigitSet(), count: cells.count)
    var digits = Array(repeating: 0, count: cells.count)

    /// `partial` é a soma ou o produto do que já foi posto.
    func fill(_ place: Int, _ partial: Int) {
        if place == cells.count {
            if cage.accepts(digits) { for (i, digit) in digits.enumerated() { support[i].insert(DigitSet(digit)) } }
            return
        }
        for digit in 1...side where sets[place].contains(DigitSet(digit)) {
            var next = partial
            switch cage.operation {
            case .add:
                next += digit
                guard next + cells.count - place - 1 <= cage.result else { return }
            case .multiply:
                next *= digit
                guard next <= cage.result, cage.result.isMultiple(of: next) else { continue }
            case .subtract, .divide, nil: break
            }
            guard !(0..<place).contains(where: {
                digits[$0] == digit
                    && (cells[$0] / side == cells[place] / side || cells[$0] % side == cells[place] % side)
            }) else { continue }
            digits[place] = digit
            fill(place + 1, next)
        }
    }
    fill(0, cage.operation == .multiply ? 1 : 0)
    return support[0].isEmpty ? nil : support
}

// MARK: Texto

extension KeenBoard {
    private static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")

    /// `rows` tem uma letra por casa, igual nas casas do mesmo cercado. `clues` segue a ordem em que as letras aparecem,
    /// como "12*", "5+", "3-", "2/" ou "4" para a casa sozinha.
    public init?(rows: [String], clues: [String]) {
        guard Self.sides.contains(rows.count), rows.allSatisfy({ $0.count == rows.count }) else { return nil }
        var order: [Character] = [], cells: [Character: [Int]] = [:]
        for (index, letter) in rows.joined().enumerated() {
            if cells[letter] == nil { order.append(letter) }
            cells[letter, default: []].append(index)
        }
        guard order.count == clues.count else { return nil }
        var cages: [KeenCage] = []
        for (letter, clue) in zip(order, clues) {
            let operation = clue.last.flatMap(KeenOperation.init)
            guard let result = Int(operation == nil ? clue : String(clue.dropLast())) else { return nil }
            cages.append(KeenCage(cells: cells[letter]!, operation: operation, result: result))
        }
        self.init(side: rows.count, cages: cages)
    }

    public var rows: [String] {
        (0..<side).map { row in String((0..<side).map { Self.letters[cageIndex[row * side + $0]] }) }
    }

    public var clueTexts: [String] {
        cages.map { "\($0.result)" + ($0.operation.map { String($0.rawValue) } ?? "") }
    }
}

extension KeenBoard: Codable {
    private enum CodingKeys: CodingKey { case rows, clues }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let board = KeenBoard(
            rows: try container.decode([String].self, forKey: .rows),
            clues: try container.decode([String].self, forKey: .clues))
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .rows, in: container, debugDescription: "Enunciado de Contas cercadas inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .rows)
        try container.encode(clueTexts, forKey: .clues)
    }
}
