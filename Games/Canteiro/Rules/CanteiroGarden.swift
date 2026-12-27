import SuiteCore

/// Uma forma em uma orientação, em máscaras de linhas prontas para comparar com o jardim.
struct CanteiroStencil: Sendable {
    let piece: Int
    let orientation: Int
    let cells: [GridPoint]
    /// Linhas ocupadas, a partir da linha da forma.
    let rows: InlineArray<5, UInt32>
    /// Linhas dos vizinhos pelo lado e pela quina, a partir da linha anterior e da coluna anterior à forma.
    let sides: InlineArray<7, UInt32>
    let corners: InlineArray<7, UInt32>
    let height: Int
    let width: Int

    static let all: [CanteiroStencil] = CanteiroPiece.all.flatMap { piece in
        (0..<piece.orientationCount).map { CanteiroStencil(piece, $0) }
    }
    /// Onde começam as orientações de cada peça em `all`.
    static let first: [Int] = CanteiroPiece.all.map { piece in all.firstIndex { $0.piece == piece.id }! }

    private init(_ piece: CanteiroPiece, _ orientation: Int) {
        self.piece = piece.id
        self.orientation = orientation
        cells = piece.cells(orientation)
        var rows = InlineArray<5, UInt32>(repeating: 0)
        var body = InlineArray<9, UInt32>(repeating: 0)
        for cell in cells {
            rows[cell.row] |= 1 << UInt32(cell.column)
            body[cell.row + 2] |= 1 << UInt32(cell.column + 1)
        }
        var sides = InlineArray<7, UInt32>(repeating: 0), corners = sides
        for row in 0..<7 {
            let (above, here, below) = (body[row], body[row + 1], body[row + 2])
            sides[row] = (above | below | here << 1 | here >> 1) & ~here
            corners[row] = (above << 1 | above >> 1 | below << 1 | below >> 1) & ~here & ~sides[row]
        }
        self.rows = rows
        self.sides = sides
        self.corners = corners
        height = cells.map(\.row).max()! + 1
        width = cells.map(\.column).max()! + 1
    }
}

/// O jardim em bits, para as regras e para o computador. Há uma margem de uma linha e uma coluna em volta.
struct CanteiroGarden: Sendable {
    typealias Rows = InlineArray<24, UInt32>

    /// Uma jogada: um estêncil com o canto nesta linha e coluna.
    struct Spot: Hashable, Sendable {
        var stencil: Int16
        var row: Int8
        var column: Int8
    }

    let side: Int
    let colors: Int
    /// Casas com qualquer peça e a margem.
    private(set) var taken: Rows
    /// Para cada cor, as casas que encostam de lado nas peças dela e as que encostam só pela quina.
    private(set) var beside: InlineArray<4, Rows>
    private(set) var touching: InlineArray<4, Rows>
    /// Peças ainda na mão de cada cor.
    private(set) var left: InlineArray<4, UInt32>

    static let everything: UInt32 = 1 << 21 - 1

    init(side: Int, colors: Int, starts: [GridPoint]) {
        self.side = side
        self.colors = colors
        let empty = Rows(repeating: 0)
        taken = Rows(repeating: .max)
        for row in 1...side { taken[row] = ~((1 << UInt32(side) - 1) << 1) }
        beside = InlineArray(repeating: empty)
        touching = InlineArray(repeating: empty)
        left = InlineArray(repeating: 0)
        for color in 0..<colors {
            // A primeira peça precisa cobrir a casa de saída.
            touching[color][starts[color].row + 1] = 1 << UInt32(starts[color].column + 1)
            left[color] = Self.everything
        }
    }

    /// Casas livres por onde a cor pode continuar.
    @inline(__always) func open(_ color: Int, _ row: Int) -> UInt32 {
        touching[color][row] & ~taken[row] & ~beside[color][row]
    }

    func openCount(_ color: Int) -> Int {
        var count = 0
        for row in 1...side { count += open(color, row).nonzeroBitCount }
        return count
    }

    /// A peça cabe em casas livres, não encosta de lado na própria cor e encosta pela quina.
    @inline(__always) func fits(_ stencil: borrowing CanteiroStencil, _ row: Int, _ column: Int, _ color: Int) -> Bool {
        var hits: UInt32 = 0
        let shift = UInt32(column + 1)
        for line in 0..<stencil.height {
            let cells = stencil.rows[line] << shift, r = row + 1 + line
            if cells & (taken[r] | beside[color][r]) != 0 { return false }
            hits |= cells & touching[color][r]
        }
        return hits != 0
    }

    func isLegal(_ spot: Spot, _ color: Int) -> Bool {
        let stencil = CanteiroStencil.all[Int(spot.stencil)]
        guard left[color] >> UInt32(stencil.piece) & 1 == 1, spot.row >= 0, spot.column >= 0,
              Int(spot.row) + stencil.height <= side, Int(spot.column) + stencil.width <= side else { return false }
        return fits(stencil, Int(spot.row), Int(spot.column), color)
    }

    mutating func place(_ spot: Spot, _ color: Int) {
        let stencil = CanteiroStencil.all[Int(spot.stencil)], shift = UInt32(spot.column), row = Int(spot.row)
        left[color] &= ~(1 << UInt32(stencil.piece))
        for line in 0..<stencil.height { taken[row + 1 + line] |= stencil.rows[line] << (shift + 1) }
        for line in 0..<stencil.height + 2 {
            beside[color][row + line] |= stencil.sides[line] << shift
            touching[color][row + line] |= stencil.corners[line] << shift
        }
    }

    /// Chama `body` com cada jogada legal, uma vez só. Para se ele devolver `false`.
    func forEachSpot(_ color: Int, pieces: UInt32 = everything, _ body: (Spot) -> Bool) {
        let hand = left[color] & pieces
        guard hand != 0 else { return }
        var anchors = Rows(repeating: 0), isStuck = true
        for row in 1...side {
            anchors[row] = open(color, row)
            if anchors[row] != 0 { isStuck = false }
        }
        guard !isStuck else { return }
        CanteiroStencil.all.withUnsafeBufferPointer { stencils in
            for index in stencils.indices where hand >> UInt32(stencils[index].piece) & 1 == 1 {
                let (height, width) = (stencils[index].height, stencils[index].width)
                for row in 0...side - height {
                    // Sem saída nestas linhas, nada a testar.
                    var near: UInt32 = 0
                    for line in 0..<height { near |= anchors[row + 1 + line] }
                    guard near != 0 else { continue }
                    let start = max(0, near.trailingZeroBitCount - width), end = min(side - width, 30 - near.leadingZeroBitCount)
                    guard start <= end else { continue }
                    for column in start...end where fits(stencils[index], row, column, color) {
                        if !body(Spot(stencil: Int16(index), row: Int8(row), column: Int8(column))) { return }
                    }
                }
            }
        }
    }

    func hasSpot(_ color: Int) -> Bool {
        var found = false
        forEachSpot(color) { _ in
            found = true
            return false
        }
        return found
    }

    /// Quadrados que sobraram na mão.
    func squaresLeft(_ color: Int) -> Int {
        var rest = left[color], sum = 0
        while rest != 0 {
            sum += CanteiroPiece.all[rest.trailingZeroBitCount].size
            rest &= rest - 1
        }
        return sum
    }
}
