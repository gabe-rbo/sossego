import ArcadeKit

/// Grade de hexágonos em pé, com as linhas ímpares deslocadas meia casa para a direita.
///
/// Uma casa é um índice. Os lados vão de 0 a 5 no sentido horário, a partir do leste. O centro de uma casa
/// fica a uma unidade do centro das vizinhas.
public enum Hex {
    public static let columns = 28
    public static let rows = 18
    public static let count = columns * rows
    public static let rowHeight = 0.866_025_403_784_438_6
    /// Largura e altura do mapa inteiro.
    public static let width = 28.8
    public static let height = width / 1.78
    public static let center = Vector(13.75, Double(rows - 1) * rowHeight / 2)

    public static func position(_ cell: Int) -> Vector {
        let row = cell / columns
        return Vector(Double(cell % columns) + (row % 2 == 1 ? 0.5 : 0), Double(row) * rowHeight)
    }

    public static func opposite(_ side: Int) -> Int { (side + 3) % 6 }

    /// Direção do centro ao meio do lado.
    public static let ways: [Vector] = [
        Vector(1, 0), Vector(0.5, rowHeight), Vector(-0.5, rowHeight),
        Vector(-1, 0), Vector(-0.5, -rowHeight), Vector(0.5, -rowHeight),
    ]

    /// Casa vizinha, ou `nil` na borda. Vem de uma tabela porque o trânsito pergunta o tempo todo.
    public static func neighbor(_ cell: Int, _ side: Int) -> Int? {
        let found = table[cell * 6 + side]
        return found < 0 ? nil : found
    }

    private static let table: [Int] = (0..<count).flatMap { cell -> [Int] in
        let row = cell / columns, column = cell % columns, odd = row % 2
        let steps = [(0, 1), (1, odd), (1, odd - 1), (0, -1), (-1, odd - 1), (-1, odd)]
        return steps.map { step in
            let (r, c) = (row + step.0, column + step.1)
            return (0..<rows).contains(r) && (0..<columns).contains(c) ? r * columns + c : -1
        }
    }

    /// Lado de `cell` que dá em `other`, se forem vizinhas.
    public static func side(from cell: Int, to other: Int) -> Int? { (0..<6).first { table[cell * 6 + $0] == other } }

    /// Casa cujo centro está mais perto.
    public static func cell(at place: Vector) -> Int? {
        let near = Int((place.y / rowHeight).rounded())
        var best: (gap: Double, cell: Int)?
        for row in max(0, near - 1)...max(0, min(rows - 1, near + 1)) where row < rows {
            let column = Int((place.x - (row % 2 == 1 ? 0.5 : 0)).rounded())
            guard (0..<columns).contains(column) else { continue }
            let cell = row * columns + column, gap = (position(cell) - place).length
            if best == nil || gap < best!.gap { best = (gap, cell) }
        }
        return best.flatMap { $0.gap < 0.75 ? $0.cell : nil }
    }

    public static func distance(_ a: Int, _ b: Int) -> Double { (position(a) - position(b)).length }
}
