import SuiteCore

public enum MapColor: Int, CaseIterable, Codable, Sendable {
    case first, second, third, fourth
}

/// Um conjunto de cores.
public struct MapColors: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public init(_ color: MapColor) { rawValue = 1 << UInt8(color.rawValue) }

    public static let all = MapColors(rawValue: 0b1111)

    public var count: Int { rawValue.nonzeroBitCount }
    /// A única cor, se há só uma.
    public var single: MapColor? { count == 1 ? MapColor(rawValue: rawValue.trailingZeroBitCount) : nil }
    public var colors: [MapColor] { MapColor.allCases.filter { contains(MapColors($0)) } }
}

/// O mapa impresso: as regiões e as cores já dadas. Não muda durante a partida.
public struct MapBoard: Hashable, Sendable {
    public static let mostRegions = 60

    public let size: GridSize
    /// A região de cada quadradinho do papel, linha por linha.
    public let cells: [Int]
    /// Por região.
    public private(set) var givens: [MapColor?]
    /// As regiões que dividem um trecho de fronteira com cada uma, em ordem. Encostar só pela quina não conta.
    public let neighbors: [[Int]]

    public var regionCount: Int { givens.count }

    /// Recusa regiões fora de ordem, vazias ou partidas. A ordem é a do primeiro quadradinho de cada uma.
    public init?(size: GridSize, cells: [Int], givens: [MapColor?]) {
        guard cells.count == size.count, (1...Self.mostRegions).contains(givens.count),
              cells.allSatisfy(givens.indices.contains)
        else { return nil }
        var seen = 0
        for region in cells where region >= seen {
            guard region == seen else { return nil }
            seen += 1
        }
        guard seen == givens.count, piecesPerRegion(size, cells, count: seen).allSatisfy({ $0 == 1 }) else { return nil }
        self.size = size
        self.cells = cells
        self.givens = givens
        var links = Array(repeating: Set<Int>(), count: givens.count)
        for (a, b) in borders(size, cells) {
            links[a].insert(b)
            links[b].insert(a)
        }
        neighbors = links.map { $0.sorted() }
    }

    /// O mesmo desenho com outras cores dadas.
    func with(givens: [MapColor?]) -> MapBoard {
        precondition(givens.count == regionCount)
        var copy = self
        copy.givens = givens
        return copy
    }

    public func region(at point: GridPoint) -> Int? { size.contains(point) ? cells[size.index(point)] : nil }
}

/// As duas regiões de cada trecho unitário de fronteira.
func borders(_ size: GridSize, _ cells: [Int]) -> [(Int, Int)] {
    var result: [(Int, Int)] = []
    for index in cells.indices {
        if index % size.columns + 1 < size.columns, cells[index] != cells[index + 1] { result.append((cells[index], cells[index + 1])) }
        if index + size.columns < cells.count, cells[index] != cells[index + size.columns] {
            result.append((cells[index], cells[index + size.columns]))
        }
    }
    return result
}

/// Em quantos pedaços, ligados pelos lados, está cada região.
func piecesPerRegion(_ size: GridSize, _ cells: [Int], count: Int) -> [Int] {
    var pieces = Array(repeating: 0, count: count)
    var visited = Array(repeating: false, count: cells.count)
    for start in cells.indices where !visited[start] {
        pieces[cells[start]] += 1
        visited[start] = true
        var queue = [start]
        while let index = queue.popLast() {
            for next in size.neighbors(of: size.point(index)).map(size.index) where !visited[next] && cells[next] == cells[start] {
                visited[next] = true
                queue.append(next)
            }
        }
    }
    return pieces
}

// MARK: Texto

extension MapBoard {
    private static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")

    /// Uma letra por quadradinho, igual em toda a região. `colors` tem um sinal por região, na ordem em que as letras
    /// aparecem: de `1` a `4`, ou `.` sem cor.
    public init?(rows: [String], colors: String) {
        guard let columns = rows.first?.count, columns > 0, rows.allSatisfy({ $0.count == columns }) else { return nil }
        var order: [Character: Int] = [:]
        let cells = rows.joined().map { letter in
            if order[letter] == nil { order[letter] = order.count }
            return order[letter]!
        }
        var givens: [MapColor?] = []
        for symbol in colors {
            if symbol == "." {
                givens.append(nil)
            } else if symbol.isASCII, let color = symbol.wholeNumberValue.flatMap({ MapColor(rawValue: $0 - 1) }) {
                givens.append(color)
            } else {
                return nil
            }
        }
        self.init(size: GridSize(rows: rows.count, columns: columns), cells: cells, givens: givens)
    }

    public var rows: [String] {
        (0..<size.rows).map { row in String((0..<size.columns).map { Self.letters[cells[row * size.columns + $0]] }) }
    }

    public var colorText: String { givens.map { $0.map { String($0.rawValue + 1) } ?? "." }.joined() }
}

extension MapBoard: Codable {
    private enum CodingKeys: CodingKey { case rows, colors }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let board = MapBoard(
            rows: try container.decode([String].self, forKey: .rows),
            colors: try container.decode(String.self, forKey: .colors))
        else {
            throw DecodingError.dataCorruptedError(forKey: .rows, in: container, debugDescription: "Mapa inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .rows)
        try container.encode(colorText, forKey: .colors)
    }
}
