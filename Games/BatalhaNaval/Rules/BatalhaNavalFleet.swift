import SuiteCore

/// Um navio: sempre em linha reta, na horizontal ou na vertical.
public struct Ship: Codable, Hashable, Sendable {
    /// A casa mais acima e à esquerda.
    public var bow: GridPoint
    public let length: Int
    public var isHorizontal: Bool

    public init(bow: GridPoint, length: Int, isHorizontal: Bool) {
        self.bow = bow
        self.length = length
        self.isHorizontal = isHorizontal
    }

    public var points: [GridPoint] {
        (0..<length).map { isHorizontal ? GridPoint(bow.row, bow.column + $0) : GridPoint(bow.row + $0, bow.column) }
    }

    public var name: String {
        switch length {
        case 1: "Bote"
        case 2: "Submarino"
        case 3: "Cruzador"
        case 4: "Encouraçado"
        default: "Porta-aviões"
        }
    }
}

/// Um conjunto de casas em bits, para tabuleiros de até 128 casas.
struct Cells: Hashable, Sendable {
    var low: UInt64 = 0
    var high: UInt64 = 0

    @inline(__always) var isEmpty: Bool { low | high == 0 }
    @inline(__always) var count: Int { low.nonzeroBitCount + high.nonzeroBitCount }
    /// O menor índice. Só vale se não estiver vazio.
    @inline(__always) var first: Int { low != 0 ? low.trailingZeroBitCount : 64 + high.trailingZeroBitCount }

    @inline(__always) func contains(_ index: Int) -> Bool {
        (index < 64 ? low >> UInt64(index) : high >> UInt64(index - 64)) & 1 == 1
    }

    @inline(__always) mutating func insert(_ index: Int) {
        if index < 64 { low |= 1 << UInt64(index) } else { high |= 1 << UInt64(index - 64) }
    }

    @inline(__always) static func | (a: Cells, b: Cells) -> Cells { Cells(low: a.low | b.low, high: a.high | b.high) }
    @inline(__always) static func & (a: Cells, b: Cells) -> Cells { Cells(low: a.low & b.low, high: a.high & b.high) }
    @inline(__always) func subtracting(_ other: Cells) -> Cells { Cells(low: low & ~other.low, high: high & ~other.high) }
    @inline(__always) func meets(_ other: Cells) -> Bool { !(self & other).isEmpty }

    var indices: [Int] {
        var rest = self, list: [Int] = []
        while !rest.isEmpty {
            let index = rest.first
            list.append(index)
            if index < 64 { rest.low &= rest.low - 1 } else { rest.high &= rest.high - 1 }
        }
        return list
    }
}

/// Um lugar possível para um navio.
struct Berth: Sendable {
    let ship: Ship
    let cells: Cells
    /// As casas que outro navio não pode ocupar: as dele e, se navios não podem se encostar, as vizinhas.
    let reach: Cells
}

/// Todos os lugares possíveis em um tabuleiro.
struct Harbor: Sendable {
    let size: GridSize
    /// Por comprimento do navio.
    private let berths: [[Berth]]

    init(side: Int, allowsTouching: Bool) {
        let size = GridSize(rows: side, columns: side)
        self.size = size
        berths = (0...5).map { length in
            guard length > 0 else { return [] }
            return size.points.flatMap { bow in
                // Um navio de uma casa é igual nas duas direções.
                (length == 1 ? [true] : [true, false]).compactMap { isHorizontal -> Berth? in
                    let ship = Ship(bow: bow, length: length, isHorizontal: isHorizontal)
                    guard ship.points.allSatisfy(size.contains) else { return nil }
                    var cells = Cells(), reach = Cells()
                    for point in ship.points {
                        cells.insert(point.row * side + point.column)
                        for row in -1...1 {
                            for col in -1...1 {
                                let near = GridPoint(point.row + row, point.column + col)
                                if size.contains(near) { reach.insert(near.row * side + near.column) }
                            }
                        }
                    }
                    return Berth(ship: ship, cells: cells, reach: allowsTouching ? cells : reach)
                }
            }
        }
    }

    func berths(_ length: Int) -> [Berth] { berths[length] }
    func index(_ point: GridPoint) -> Int { point.row * size.columns + point.column }
    func point(_ index: Int) -> GridPoint { GridPoint(index / size.columns, index % size.columns) }

    func berth(of ship: Ship) -> Berth? { berths(ship.length).first { $0.cells == cells(of: ship) } }

    private func cells(of ship: Ship) -> Cells? {
        guard ship.points.allSatisfy(size.contains) else { return nil }
        return ship.points.reduce(into: Cells()) { $0.insert(index($1)) }
    }

    /// Sorteia uma posição para cada navio, na ordem dada.
    func randomFleet(_ lengths: [Int], _ random: inout SeededGenerator) -> [Ship] {
        while true {
            var taken = Cells(), ships: [Ship] = []
            for length in lengths {
                guard let berth = random.element(of: berths(length).filter({ !$0.cells.meets(taken) })) else { break }
                taken = taken | berth.reach
                ships.append(berth.ship)
            }
            if ships.count == lengths.count { return ships }
        }
    }

    /// Se todos cabem no tabuleiro sem se cruzar nem se encostar onde não pode.
    func isValid(_ ships: [Ship]) -> Bool {
        var taken = Cells()
        for ship in ships {
            guard let berth = berth(of: ship), !berth.cells.meets(taken) else { return false }
            taken = taken | berth.reach
        }
        return true
    }
}
