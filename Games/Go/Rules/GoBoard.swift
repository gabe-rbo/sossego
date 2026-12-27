import SuiteCore

public enum GoColor: UInt8, CaseIterable, Codable, Hashable, Sendable {
    case black = 1, white = 2

    public var opposite: GoColor { self == .black ? .white : .black }
    public var seat: Seat { Seat(self == .black ? 0 : 1) }
    public var name: String { self == .black ? "Pretas" : "Brancas" }
}

/// As pedras no tabuleiro. Simples e conferível; a busca usa a versão rápida, `GoSim`.
public struct GoBoard: Hashable, Sendable {
    public let side: Int
    /// Por linhas; zero é vazio, os outros valores são os de `GoColor`.
    private(set) var cells: [UInt8]

    public init(side: Int) {
        self.side = side
        cells = Array(repeating: 0, count: side * side)
    }

    public var size: GridSize { GridSize(rows: side, columns: side) }
    public func color(at point: GridPoint) -> GoColor? { GoColor(rawValue: cells[size.index(point)]) }
    public func count(of color: GoColor) -> Int { cells.count { $0 == color.rawValue } }

    mutating func set(_ point: GridPoint, _ color: GoColor?) { cells[size.index(point)] = color?.rawValue ?? 0 }

    /// O grupo ligado a esta pedra, ou a região vazia ligada a este ponto, e as cores que o cercam.
    func region(at start: GridPoint) -> (points: [GridPoint], borders: Set<UInt8>) {
        let kind = cells[size.index(start)]
        var seen: Set<GridPoint> = [start], points = [start], borders: Set<UInt8> = []
        var next = 0
        while next < points.count {
            for near in size.neighbors(of: points[next]) {
                if cells[size.index(near)] != kind {
                    borders.insert(cells[size.index(near)])
                } else if seen.insert(near).inserted {
                    points.append(near)
                }
            }
            next += 1
        }
        return (points, borders)
    }

    public func group(at point: GridPoint) -> [GridPoint] { color(at: point) == nil ? [] : region(at: point).points }

    public func liberties(of group: [GridPoint]) -> Int {
        Set(group.flatMap { size.neighbors(of: $0) }.filter { color(at: $0) == nil }).count
    }

    /// Põe uma pedra e tira os grupos que ficaram sem liberdades. `nil` se a casa está ocupada ou a jogada seria
    /// suicídio.
    func playing(_ color: GoColor, at point: GridPoint) -> (board: GoBoard, captured: [GridPoint])? {
        guard size.contains(point), self.color(at: point) == nil else { return nil }
        var next = self
        next.set(point, color)
        var captured: [GridPoint] = []
        for near in size.neighbors(of: point) where next.color(at: near) == color.opposite {
            let group = next.group(at: near)
            guard next.liberties(of: group) == 0 else { continue }
            for stone in group { next.set(stone, nil) }
            captured += group
        }
        if captured.isEmpty, next.liberties(of: next.group(at: point)) == 0 { return nil }
        return (next, captured)
    }

    /// De quem é cada ponto na contagem por área: a pedra, ou o vazio cercado por uma cor só.
    public func owners() -> [GoColor?] {
        var owners = cells.map { GoColor(rawValue: $0) }
        var seen: Set<GridPoint> = []
        for point in size.points where color(at: point) == nil && !seen.contains(point) {
            let (points, borders) = region(at: point)
            seen.formUnion(points)
            guard borders.count == 1, let owner = GoColor(rawValue: borders.first!) else { continue }
            for empty in points { owners[size.index(empty)] = owner }
        }
        return owners
    }

    func removing(_ points: some Sequence<GridPoint>) -> GoBoard {
        var next = self
        for point in points { next.set(point, nil) }
        return next
    }

    // MARK: Identidade da posição

    private static let keys: [UInt64] = {
        var random = SeededGenerator(seed: 0x60)
        return (0..<19 * 19 * 2).map { _ in random.next() }
    }()

    /// Um número que muda com qualquer pedra, para reconhecer posições repetidas.
    var key: UInt64 {
        cells.indices.reduce(0) { key, index in
            cells[index] == 0 ? key : key ^ Self.keys[index * 2 + Int(cells[index]) - 1]
        }
    }
}

extension GoBoard: Codable {
    /// Uma linha por fileira: `.` vazio, `X` preta, `O` branca.
    public init?(_ text: String) {
        let rows = text.split(separator: "\n").map { $0.filter { $0 != " " } }
        guard GoRules.sides.contains(rows.count), rows.allSatisfy({ $0.count == rows.count }) else { return nil }
        self.init(side: rows.count)
        for (row, line) in rows.enumerated() {
            for (column, character) in line.enumerated() {
                switch character {
                case ".": break
                case "X": set(GridPoint(row, column), .black)
                case "O": set(GridPoint(row, column), .white)
                default: return nil
                }
            }
        }
    }

    public var text: String {
        (0..<side).map { row in
            String(cells[row * side..<(row + 1) * side].map { $0 == 0 ? "." : $0 == 1 ? "X" : "O" })
        }.joined(separator: "\n")
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = GoBoard(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro impossível")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }
}
