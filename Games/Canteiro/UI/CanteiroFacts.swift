import CanteiroRules
import SuiteCore

/// Tudo o que a tela precisa saber sobre a cor cuja mão está à vista, calculado uma vez por posição.
///
/// `openCorners`, `plantable` e `canPlant` das regras falam só da cor da vez. Enquanto o computador pensa, a mão
/// mostrada continua sendo a da pessoa, então as contas saem daqui, a partir de `cells` e `hand(of:)`.
struct CanteiroFacts {
    let state: CanteiroState
    /// A cor cuja mão está à vista.
    let color: Int
    let cells: [Int?]
    let hand: Set<CanteiroPiece>
    let corners: Set<GridPoint>
    private(set) var plantable: Set<CanteiroPiece> = []

    var side: Int { state.side }
    var isFirst: Bool { hand.count == CanteiroPiece.all.count }
    var start: GridPoint { state.options.table.starts[color] }
    /// A vez é desta cor, e ela é de uma pessoa.
    var isPersonsTurn: Bool {
        !state.isOver && state.turn == color
            && !state.computerSeats.contains(state.options.table.seat(of: color))
    }

    init(_ state: CanteiroState) {
        let color = Self.shownColor(state)
        self.state = state
        self.color = color
        cells = state.cells
        hand = Set(state.hand(of: color))
        corners = Self.corners(of: color, in: state, cells: cells)
        plantable = hand.filter { spot(for: $0) != nil }
    }

    /// Entre pessoas, a cor da vez. Contra o computador, a cor da pessoa que joga agora ou em seguida.
    static func shownColor(_ state: CanteiroState) -> Int {
        guard state.options.opponent.level != nil else { return state.turn }
        let table = state.options.table
        let order = (0..<state.colorCount).map { (state.turn + $0) % state.colorCount }
        let mine = order.filter { table.seat(of: $0) == state.personSeat }
        return mine.first { !state.stuck.contains($0) } ?? mine.min() ?? 0
    }

    private static func corners(of color: Int, in state: CanteiroState, cells: [Int?]) -> Set<GridPoint> {
        let side = state.side
        func isMine(_ row: Int, _ column: Int) -> Bool {
            row >= 0 && column >= 0 && row < side && column < side && cells[row * side + column] == color
        }
        guard cells.contains(color) else {
            let start = state.options.table.starts[color]
            return cells[start.row * side + start.column] == nil ? [start] : []
        }
        var found: Set<GridPoint> = []
        for row in 0..<side {
            for column in 0..<side where cells[row * side + column] == nil {
                if isMine(row - 1, column) || isMine(row + 1, column)
                    || isMine(row, column - 1) || isMine(row, column + 1) { continue }
                if isMine(row - 1, column - 1) || isMine(row - 1, column + 1)
                    || isMine(row + 1, column - 1) || isMine(row + 1, column + 1) {
                    found.insert(GridPoint(row, column))
                }
            }
        }
        return found
    }

    /// Por que esta peça não pode ficar aqui. `nil` quando pode.
    func problem(_ points: [GridPoint]) -> String? {
        func value(_ row: Int, _ column: Int) -> Int? {
            row >= 0 && column >= 0 && row < side && column < side ? cells[row * side + column] : nil
        }
        if points.contains(where: { value($0.row, $0.column) != nil }) { return "Ocupado" }
        if points.contains(where: { point in
            value(point.row - 1, point.column) == color || value(point.row + 1, point.column) == color
                || value(point.row, point.column - 1) == color || value(point.row, point.column + 1) == color
        }) { return "Encosta de lado na sua cor" }
        if !points.contains(where: corners.contains) {
            return isFirst ? "Cubra a sua casa de saída" : "Precisa tocar uma quina sua"
        }
        return nil
    }

    /// Algum lugar onde a peça cabe, de preferência na orientação pedida. É onde o teclado a mostra primeiro.
    func spot(for piece: CanteiroPiece, preferring first: Int = 0) -> CanteiroRules.Move? {
        guard !corners.isEmpty else { return nil }
        let ordered = corners.sorted()
        for step in 0..<piece.orientationCount {
            let orientation = (first + step) % piece.orientationCount
            let shape = piece.cells(orientation)
            for corner in ordered {
                for anchor in shape {
                    let move = CanteiroRules.Move(
                        piece: piece, orientation: orientation,
                        origin: GridPoint(corner.row - anchor.row, corner.column - anchor.column))
                    let points = move.cells
                    if points.allSatisfy({ $0.row >= 0 && $0.column >= 0 && $0.row < side && $0.column < side }),
                       problem(points) == nil {
                        return move
                    }
                }
            }
        }
        return nil
    }
}

extension CanteiroPiece {
    func height(_ orientation: Int) -> Int { cells(orientation).map(\.row).max()! + 1 }
    func width(_ orientation: Int) -> Int { cells(orientation).map(\.column).max()! + 1 }

    /// A orientação mais deitada, que é como a forma aparece na mão.
    var resting: Int { (0..<orientationCount).min { (height($0), $0) < (height($1), $1) }! }

    /// O quadrado mais perto do meio: é por ele que a peça é segurada.
    func grip(_ orientation: Int) -> GridPoint {
        let shape = cells(orientation)
        let row = Double(shape.map(\.row).reduce(0, +)) / Double(shape.count)
        let column = Double(shape.map(\.column).reduce(0, +)) / Double(shape.count)
        func distance(_ point: GridPoint) -> Double { abs(Double(point.row) - row) + abs(Double(point.column) - column) }
        return shape.min { (distance($0), $0) < (distance($1), $1) }!
    }
}
