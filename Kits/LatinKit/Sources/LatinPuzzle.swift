/// Uma exigência sobre algumas casas, além de não repetir números em linhas e colunas.
public struct LatinClue: Sendable {
    /// Índices lineares.
    public let cells: [Int]
    /// Recebe o que cada casa ainda pode ter, na ordem de `cells`. Devolve os números que cada uma tem em alguma
    /// arrumação que cumpre a exigência, ou `nil` se nenhuma cumpre.
    public let support: @Sendable ([DigitSet]) -> [DigitSet]?

    public init(cells: [Int], support: @escaping @Sendable ([DigitSet]) -> [DigitSet]?) {
        self.cells = cells
        self.support = support
    }
}

/// Um quadrado latino a completar: cada número de 1 a `side` aparece uma vez em cada linha e em cada coluna.
public struct LatinPuzzle: Sendable {
    public let side: Int
    /// Os números impressos, linha por linha. 0 é casa vazia.
    public var givens: [Int]
    public var clues: [LatinClue]

    public init(side: Int, givens: [Int]? = nil, clues: [LatinClue]) {
        precondition((1...9).contains(side))
        self.side = side
        self.givens = givens ?? Array(repeating: 0, count: side * side)
        self.clues = clues
        precondition(self.givens.count == side * side)
    }

    /// As linhas e depois as colunas: `side * 2` listas de casas.
    public static func lines(side: Int) -> [[Int]] {
        (0..<side).map { row in (0..<side).map { row * side + $0 } }
            + (0..<side).map { column in (0..<side).map { $0 * side + column } }
    }

    /// As casas da mesma linha e da mesma coluna, sem ela.
    public static func peers(of cell: Int, side: Int) -> [Int] {
        (0..<side).flatMap { [cell / side * side + $0, $0 * side + cell % side] }.filter { $0 != cell }
    }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum LatinDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar uma linha, uma coluna ou uma pista de cada vez.
    case easy
    /// Também é preciso anotar o que cada pista descarta e cruzar as anotações.
    case medium
    /// Também é preciso supor um único número e seguir as consequências diretas até um absurdo.
    /// Nunca se faz uma suposição dentro de outra.
    case hard

    public var title: String {
        switch self {
        case .easy: "Fácil"
        case .medium: "Médio"
        case .hard: "Difícil"
        }
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}
