import SuiteCore

/// Tabuleiro da busca: um vetor plano com uma moldura de uma casa em volta. As casas da moldura já têm a cor
/// da borda, e os quatro cantos dela valem para as duas cores, então as regras locais não precisam de exceções.
struct HexGrid {
    typealias Cell = UInt8

    static let empty: Cell = 0
    static let red = HexColor.red.rawValue
    static let blue = HexColor.blue.rawValue

    let side: Int
    let width: Int
    /// As seis vizinhas em ordem circular. Duas vizinhas seguidas também se tocam.
    let ring: [Int]
    /// Índices das casas do tabuleiro, sem a moldura.
    let playable: [Int]
    var cells: [Cell]

    init(_ board: HexBoard) {
        side = board.side
        width = side + 2
        ring = [-width, -width + 1, 1, width, width - 1, -1]
        cells = Array(repeating: Self.empty, count: width * width)
        for i in 0..<width {
            cells[i] |= Self.red
            cells[(width - 1) * width + i] |= Self.red
            cells[i * width] |= Self.blue
            cells[i * width + width - 1] |= Self.blue
        }
        var playable: [Int] = []
        for point in board.size.points {
            let index = (point.row + 1) * width + point.column + 1
            playable.append(index)
            cells[index] = board[point]?.rawValue ?? Self.empty
        }
        self.playable = playable
    }

    func index(_ point: GridPoint) -> Int { (point.row + 1) * width + point.column + 1 }
    func isFrame(_ index: Int) -> Bool {
        let (row, column) = (index / width, index % width)
        return row == 0 || column == 0 || row == side + 1 || column == side + 1
    }
    func point(_ index: Int) -> GridPoint { GridPoint(index / width - 1, index % width - 1) }
}

/// Casas mortas: nenhuma maneira de preencher o resto muda quem ganha por causa delas.
///
/// Uma casa só importa se, com as vizinhas preenchidas, cada cor aparece em pelo menos dois grupos separados
/// em volta dela. Dando a volta, isso são quatro trocas de cor ou mais.
enum HexDeadCells {
    /// Indexada pelas seis vizinhas, dois bits cada.
    static let table: [Bool] = (0..<4096).map { code in
        let ring = (0..<6).map { UInt8(code >> (2 * $0) & 3) }
        return (0..<64).allSatisfy { fill in
            let colors = (0..<6).map { i in
                // Vazia, ou canto que vale para as duas cores: considera os dois casos.
                ring[i] == 0 || ring[i] == 3 ? UInt8(fill >> i & 1) + 1 : ring[i]
            }
            return (0..<6).count { colors[$0] != colors[($0 + 1) % 6] } < 4
        }
    }
}
