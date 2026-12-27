import SuiteCore
@testable import VeredasRules

/// Um segundo juiz, que não divide código com as regras: cada peça é um desenho de letras, a mesa é um grande
/// desenho, e as regiões saem de pintar a mesa inteira a cada jogada.
///
/// `F` mata, `I` ipê na mata, `t` trilha, `b` trilha por cima de outra, `.` campo, `L` mirante, `x` encontro de
/// trilhas, `#` canto.
struct Judge {
    static let side = 7
    static let drawings: [[String]] = """
        #.....# ....... ....... ...L... ....... ....... #.....#
        #.....# ....... ....... ...L... ...t... ...t... #..t..#
        #.....# ....... ....... tttLttt ....... ....... #.....#
        #FFFFF# ..FFF.. ....... ...L... ....... ....... #.....#
        #..t..# ...t... ...t... ...t... ...t... ...t... #..t..#
        #.....# ....... ....... tttt... ...t... ...t... #..t..#
        #.....# ....... ....... tttxttt ...t... ...t... #..t..#
        #..t..# ...t... ...t... tttxttt ...t... ...t... #..t..#
        #..t..# ...t... ...t... tttbttt ...t... ...t... #..t..#
        #.....# ....... ....... ....... ...t... ...t... #..t..#
        #FFFFF# ..FFF.. ....... ....... ....... ....... #.....#
        #FFFFF# ..FFF.. ....... ttttttt ....... ....... #.....#
        #FFFFF# ..FFF.. ....... ...tttt ...t... ...t... #..t..#
        #FFFFF# ..FFF.. ....... tttt... ...t... ...t... #..t..#
        #FFFFF# ..FFF.. ....... tttxttt ...t... ...t... #..t..#
        #FFFFF# .FFFFF. ..FFF.. ...t... ...t... ...t... #..t..#
        #FFFFF# ..FFFFF ...FFFF ....FFF .....FF ......F #.....#
        #FFFFF# ..FFFFF ...FIFF ....FFF .....FF ......F #.....#
        #FFFFF# ..FFFFF ....FFF ttt..FF ..t..FF ..tt..F #..t..#
        #FFFFF# ..FFFFF ....IFF ttt..FF ..t..FF ..tt..F #..t..#
        #FFFFF# ..FFF.F ......F .....FF .....FF ......F #.....#
        #FFFFF# ..FFF.. ....... ....... ....... ..FFF.. #FFFFF#
        #FFFFF# ..FFF.. ....... ttttttt ....... ..FFF.. #FFFFF#
        #FFFFF# ..FFF.F ......F tttt.FF ...t.FF ...t..F #..t..#
        #FFFFF# ..FFFFF ...FFFF .....FF ......F ..FFF.F #FFFFF#
        #FFFFF# F.FFF.F F.....F FF...FF FF...FF F.....F #.....#
        #FFFFF# .FFFFF. ..FFF.. ..FFF.. ..FFF.. .FFFFF. #FFFFF#
        #FFFFF# .FFFFF. ..FFF.. ..FIF.. ..FFF.. .FFFFF. #FFFFF#
        #FFFFF# .FFFFF. ..FFF.. ..FFttt ..FFF.. .FFFFF. #FFFFF#
        #FFFFF# FFFFFFF FFFFFFF FFFFFFF FF...FF F.....F #.....#
        #FFFFF# FFFFFFF FFFIFFF FFFFFFF FF...FF F.....F #.....#
        #FFFFF# FFFFFFF FFFFFFF FFFFFFF FF.t.FF F..t..F #..t..#
        #FFFFF# FFFFFFF FFFIFFF FFFFFFF FF.t.FF F..t..F #..t..#
        #FFFFF# FFFFFFF FFFIFFF FFFFFFF FFIFFFF FFFFFFF #FFFFF#
        """.split(separator: "\n").map { $0.split(separator: " ").map(String.init) }

    typealias Cell = GridPoint

    let options: VeredasOptions
    var board: [Cell: Character] = [:]
    var tiles: [GridPoint] = []
    var scores: [Int]
    var hands: [Int]
    /// Casa do desenho em que está cada bandeirinha.
    var flags: [Cell: Int] = [:]

    init(options: VeredasOptions) {
        self.options = options
        scores = Array(repeating: 0, count: options.players)
        hands = Array(repeating: options.flags, count: options.players)
        put(Tile.start, at: GridPoint(0, 0), rotation: 0)
    }

    static func turned(_ cell: Cell, _ rotation: Int) -> Cell {
        (0..<rotation).reduce(cell) { cell, _ in Cell(cell.column, side - 1 - cell.row) }
    }

    private mutating func put(_ kind: Int, at point: GridPoint, rotation: Int) {
        tiles.append(point)
        for (row, line) in Self.drawings[kind].enumerated() {
            for (column, letter) in line.enumerated() {
                let cell = Self.turned(Cell(row, column), rotation)
                board[Cell(point.row * Self.side + cell.row, point.column * Self.side + cell.column)] = letter
            }
        }
    }

    private func tile(of cell: Cell) -> GridPoint {
        func floored(_ value: Int) -> Int { value >= 0 ? value / Self.side : (value + 1) / Self.side - 1 }
        return GridPoint(floored(cell.row), floored(cell.column))
    }

    private static func family(_ letter: Character) -> Character? {
        switch letter {
        case "F", "I": "F"
        case "t", "b": "t"
        case ".": "."
        case "L": "L"
        default: nil
        }
    }

    /// A região que passa por uma casa do desenho.
    func region(from start: Cell) -> Set<Cell> {
        guard let letter = board[start], let family = Self.family(letter) else { return [] }
        var seen: Set<Cell> = [start], stack = [start]
        while let cell = stack.popLast() {
            for direction in GridDirection.allCases {
                var next = cell.moved(direction)
                guard let letter = board[next], Self.family(letter) == family else { continue }
                // A pinguela só se atravessa em linha reta, e fica fora das duas trilhas.
                if letter == "b" { next = next.moved(direction) }
                if seen.insert(next).inserted { stack.append(next) }
            }
        }
        return seen
    }

    func isOpen(_ region: Set<Cell>) -> Bool {
        region.contains { cell in GridDirection.allCases.contains { board[cell.moved($0)] == nil } }
    }

    private func around(_ point: GridPoint) -> Int {
        tiles.count { abs($0.row - point.row) <= 1 && abs($0.column - point.column) <= 1 }
    }

    private func value(_ region: Set<Cell>) -> Int {
        let cell = region.first!, count = Set(region.map(tile)).count
        switch Self.family(board[cell]!)! {
        case "t": return isOpen(region) && !options.scoresUnfinished ? 0 : count
        case "F":
            let total = count + region.count { board[$0] == "I" }
            if isOpen(region) { return options.scoresUnfinished ? total : 0 }
            return options.halvesSmallForests && count == 2 ? total : total * 2
        case "L": return around(tile(of: cell))
        default:
            var forests: [Set<Cell>] = []
            for cell in region {
                for direction in GridDirection.allCases {
                    let next = cell.moved(direction)
                    guard let letter = board[next], Self.family(letter) == "F",
                          !forests.contains(where: { $0.contains(next) }) else { continue }
                    forests.append(self.region(from: next))
                }
            }
            return options.scoresMeadows ? 3 * forests.count { !isOpen($0) } : 0
        }
    }

    private mutating func pay(_ region: Set<Cell>) -> [Int] {
        var counts = Array(repeating: 0, count: options.players)
        for (cell, player) in flags where region.contains(cell) { counts[player] += 1 }
        if let most = counts.max(), most > 0 {
            for player in counts.indices where counts[player] == most { scores[player] += value(region) }
        }
        return counts
    }

    /// Uma casa do desenho que pertence ao trecho.
    static func cell(of segment: Tile.Segment) -> Cell {
        let middle = [Cell(0, 3), Cell(3, 6), Cell(6, 3), Cell(3, 0)]
        let halves = [Cell(0, 1), Cell(0, 5), Cell(1, 6), Cell(5, 6), Cell(6, 5), Cell(6, 1), Cell(5, 0), Cell(1, 0)]
        switch segment.landmark {
        case .lookout: return Cell(3, 3)
        case .meadow: return halves[segment.halves.trailingZeroBitCount]
        default: return middle[segment.edges.trailingZeroBitCount]
        }
    }

    /// Devolve `false` se a bandeirinha não podia ir ali.
    mutating func play(_ kind: Int, _ move: VeredasMove, by player: Int) -> Bool {
        put(kind, at: move.point, rotation: move.rotation)
        func global(_ cell: Cell) -> Cell {
            Cell(move.point.row * Self.side + cell.row, move.point.column * Self.side + cell.column)
        }
        if let claim = move.claim {
            let cell = global(Self.turned(Self.cell(of: Tile.all[kind].segments[claim]), move.rotation))
            let region = region(from: cell)
            guard hands[player] > 0, !flags.keys.contains(where: region.contains) else { return false }
            flags[cell] = player
            hands[player] -= 1
        }
        // Fecha o que não tem mais borda aberta, em qualquer lugar da mesa.
        for cell in flags.keys.sorted() where flags[cell] != nil {
            let region = region(from: cell), family = Self.family(board[cell]!)!
            let isDone = family == "L" ? around(tile(of: cell)) == 9 : family != "." && !isOpen(region)
            guard isDone else { continue }
            for (player, count) in pay(region).enumerated() { hands[player] += count }
            flags = flags.filter { !region.contains($0.key) }
        }
        return true
    }

    mutating func finish() {
        var counted: [Set<Cell>] = []
        for cell in flags.keys.sorted() where !counted.contains(where: { $0.contains(cell) }) {
            let region = region(from: cell)
            counted.append(region)
            _ = pay(region)
        }
    }
}
