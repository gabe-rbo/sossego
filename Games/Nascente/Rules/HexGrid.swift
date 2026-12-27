/// O tabuleiro de hexágonos: linhas deitadas, as ímpares meia casa à direita. Uma casa é um número, linha por linha.
public struct HexGrid: Sendable {
    public let width: Int, height: Int
    public let neighbors: [[Int]]
    /// `disks[raio][casa]`: as casas a até `raio` de distância, com a própria.
    private let disks: [[[Int]]]
    private let distances: [UInt8]

    public var count: Int { width * height }

    init(width: Int, height: Int) {
        (self.width, self.height) = (width, height)
        let count = width * height
        func cube(_ tile: Int) -> (Int, Int) {
            let row = tile / width
            return (tile % width - (row - (row & 1)) / 2, row)
        }
        var distances = [UInt8](repeating: 0, count: count * count)
        for a in 0..<count {
            let x = cube(a)
            for b in 0..<count {
                let y = cube(b), q = x.0 - y.0, r = x.1 - y.1
                distances[a * count + b] = UInt8((abs(q) + abs(r) + abs(q + r)) / 2)
            }
        }
        self.distances = distances
        disks = (0...3).map { radius in (0..<count).map { a in (0..<count).filter { distances[a * count + $0] <= radius } } }
        neighbors = (0..<count).map { tile in
            (0..<6).compactMap { Self.step(tile, $0, width, height) }
        }
    }

    /// A casa vizinha pelo lado `side`: 0 é nordeste, e segue no sentido do relógio. `nil` fora do mapa.
    public func neighbor(_ tile: Int, side: Int) -> Int? { Self.step(tile, side, width, height) }

    private static func step(_ tile: Int, _ side: Int, _ width: Int, _ height: Int) -> Int? {
        let row = tile / width, odd = row & 1
        let (dx, dy) = [(odd, -1), (1, 0), (odd, 1), (odd - 1, 1), (-1, 0), (odd - 1, -1)][side]
        let (x, y) = (tile % width + dx, row + dy)
        return (0..<width).contains(x) && (0..<height).contains(y) ? y * width + x : nil
    }

    public func distance(_ a: Int, _ b: Int) -> Int { Int(distances[a * count + b]) }
    public func disk(_ tile: Int, _ radius: Int) -> [Int] { disks[radius][tile] }
    /// Quantas casas separam esta da borda.
    func margin(_ tile: Int) -> Int { min(tile % width, width - 1 - tile % width, tile / width, height - 1 - tile / width) }

    static let small = HexGrid(width: 11, height: 8)
    static let medium = HexGrid(width: 14, height: 10)
    static let large = HexGrid(width: 17, height: 10)
}

/// Um conjunto de casas em três palavras, barato de copiar e de guardar.
public struct TileSet: Codable, Hashable, Sendable {
    private var a: UInt64 = 0, b: UInt64 = 0, c: UInt64 = 0

    public init() {}
    init(all count: Int) { for tile in 0..<count { insert(tile) } }

    public func contains(_ tile: Int) -> Bool {
        let bit = UInt64(1) << UInt64(tile & 63)
        return switch tile >> 6 {
        case 0: a & bit != 0
        case 1: b & bit != 0
        default: c & bit != 0
        }
    }

    /// Verdadeiro se a casa ainda não estava.
    @discardableResult mutating func insert(_ tile: Int) -> Bool {
        guard !contains(tile) else { return false }
        let bit = UInt64(1) << UInt64(tile & 63)
        switch tile >> 6 {
        case 0: a |= bit
        case 1: b |= bit
        default: c |= bit
        }
        return true
    }

    public var count: Int { a.nonzeroBitCount + b.nonzeroBitCount + c.nonzeroBitCount }
}
