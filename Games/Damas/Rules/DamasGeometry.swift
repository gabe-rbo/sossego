import SuiteCore

/// As casas escuras de um tabuleiro, numeradas a partir de zero na ordem da notação oficial: da esquerda para a
/// direita e de cima para baixo, com as pretas em cima. A casa escura de canto fica embaixo à esquerda.
public struct DamasGeometry: @unchecked Sendable {
    /// Direções diagonais: 0 cima-esquerda, 1 cima-direita, 2 baixo-esquerda, 3 baixo-direita.
    static let directions = 0..<4

    public let side: Int
    /// Casas escuras.
    public let count: Int
    /// `neighbors[casa * 4 + direção]`, ou -1 fora do tabuleiro. Nunca é liberado: há só dois tabuleiros.
    let neighbors: UnsafePointer<Int8>
    /// Valor de posição de uma pedra branca em cada casa; para as pretas, gire o tabuleiro.
    let menValues: UnsafePointer<Int16>
    let kingValues: UnsafePointer<Int16>
    let topRow: UInt64
    let bottomRow: UInt64
    /// A diagonal que liga dois cantos escuros, onde uma dama sozinha se defende.
    let mainDiagonal: UInt64

    private static let eight = DamasGeometry(side: 8)
    private static let ten = DamasGeometry(side: 10)

    public static func of(side: Int8) -> DamasGeometry { side == 8 ? eight : ten }

    private init(side: Int) {
        self.side = side
        count = side * side / 2
        let neighbors = UnsafeMutablePointer<Int8>.allocate(capacity: count * 4)
        let menValues = UnsafeMutablePointer<Int16>.allocate(capacity: count)
        let kingValues = UnsafeMutablePointer<Int16>.allocate(capacity: count)
        var (top, bottom, diagonal) = (UInt64(0), UInt64(0), UInt64(0))
        for square in 0..<count {
            let row = square / (side / 2)
            let column = square % (side / 2) * 2 + (row % 2 == 0 ? 1 : 0)
            for (direction, step) in [(-1, -1), (-1, 1), (1, -1), (1, 1)].enumerated() {
                let (r, c) = (row + step.0, column + step.1)
                let exists = (0..<side).contains(r) && (0..<side).contains(c)
                neighbors[square * 4 + direction] = exists ? Int8((r * side + c) / 2) : -1
            }
            if row == 0 { top |= 1 << UInt64(square) }
            if row == side - 1 { bottom |= 1 << UInt64(square) }
            if row + column == side - 1 { diagonal |= 1 << UInt64(square) }
            // Avançar vale pouco até perto da coroação; o centro vale mais que as bordas.
            let advance = side - 1 - row
            let edge = min(column, side - 1 - column)
            let center = min(edge, 3) * 2
            let advanceValue = advance >= side - 3 ? advance * 5 : advance * 2
            menValues[square] = Int16(advanceValue + center + (advance == 0 ? 9 : 0))
            kingValues[square] = Int16(min(edge, min(row, side - 1 - row)) * 3)
        }
        self.neighbors = UnsafePointer(neighbors)
        self.menValues = UnsafePointer(menValues)
        self.kingValues = UnsafePointer(kingValues)
        (topRow, bottomRow, mainDiagonal) = (top, bottom, diagonal)
    }

    public func point(of square: Int) -> GridPoint {
        let row = square / (side / 2)
        return GridPoint(row, square % (side / 2) * 2 + (row % 2 == 0 ? 1 : 0))
    }

    /// `nil` fora do tabuleiro ou em casa clara.
    public func square(at point: GridPoint) -> Int? {
        guard (0..<side).contains(point.row), (0..<side).contains(point.column), (point.row + point.column) % 2 == 1
        else { return nil }
        return (point.row * side + point.column) / 2
    }

    @inline(__always) func neighbor(_ square: Int, _ direction: Int) -> Int {
        Int(neighbors[square &* 4 &+ direction])
    }
}
