/// Os mapas. Todos têm dezenove terrenos cercados de rio; muda o desenho.
public enum RincaoMap: String, CaseIterable, Codable, Sendable {
    case clearing, valley, lagoon

    public var name: String {
        switch self {
        case .clearing: "Clareira"
        case .valley: "Vale"
        case .lagoon: "Lagoa"
        }
    }

    public var note: String {
        switch self {
        case .clearing: "Redondo e parelho para todos."
        case .valley: "Comprido: é fácil cercar alguém."
        case .lagoon: "Uma lagoa no meio encurta o caminho dos vizinhos."
        }
    }

    /// Terrenos em cada fileira.
    var rows: [Int] {
        switch self {
        case .clearing: [3, 4, 5, 4, 3]
        case .valley: [6, 7, 6]
        case .lagoon: [4, 5, 6, 5]
        }
    }

    /// Fileira e coluna da lagoa.
    var lake: (row: Int, column: Int)? { self == .lagoon ? (2, 3) : nil }

    public var terrain: Terrain { Terrain.all[Self.allCases.firstIndex(of: self)!] }
}

/// Quem é vizinho de quem em um mapa. Terrenos, cantos e beiras são números, para as contas serem rápidas.
///
/// Os pontos usam meia largura e meia altura de hexágono como unidade, então são todos inteiros: o centro de um
/// terreno fica a (±2, 0) ou (±1, ±3) do vizinho, e os cantos a (0, ±2) ou (±1, ±1) do centro.
public struct Terrain: Sendable {
    public struct Point: Hashable, Sendable {
        public var x: Int, y: Int
        public init(_ x: Int, _ y: Int) { (self.x, self.y) = (x, y) }
        static func + (a: Self, b: Self) -> Self { Self(a.x + b.x, a.y + b.y) }
    }

    public let tiles: [Point]
    public let lakes: [Point]
    public let corners: [Point]
    /// Os dois cantos de cada beira.
    public let ends: [InlineArray<2, Int>]
    /// Os seis cantos de cada terreno, em volta.
    public let cornersOfTile: [InlineArray<6, Int>]
    /// Até três terrenos em cada canto, e -1 onde não há.
    public let tilesOfCorner: [InlineArray<3, Int>]
    /// Até três beiras e o canto do outro lado de cada uma, na mesma ordem, e -1 onde não há.
    public let edgesOfCorner: [InlineArray<3, Int>]
    public let nextToCorner: [InlineArray<3, Int>]
    /// As beiras que dão para o rio, em volta do mapa.
    public let shore: [Int]

    static let all = RincaoMap.allCases.map(Terrain.init)

    static let around = [Point(0, -2), Point(1, -1), Point(1, 1), Point(0, 2), Point(-1, 1), Point(-1, -1)]

    init(_ map: RincaoMap) {
        var tiles: [Point] = [], lakes: [Point] = []
        for (row, count) in map.rows.enumerated() {
            for column in 0..<count {
                let point = Point(2 * column - count + 1, 3 * row)
                if let lake = map.lake, lake == (row, column) { lakes.append(point) } else { tiles.append(point) }
            }
        }
        var corners: [Point] = [], cornerIndex: [Point: Int] = [:]
        var ends: [InlineArray<2, Int>] = [], edgeIndex: [[Int]: Int] = [:]
        var cornersOfTile: [InlineArray<6, Int>] = []
        var sides: [Int] = []
        for tile in tiles {
            var ring = InlineArray<6, Int>(repeating: -1)
            for (index, step) in Self.around.enumerated() {
                let point = tile + step
                if cornerIndex[point] == nil {
                    cornerIndex[point] = corners.count
                    corners.append(point)
                }
                ring[index] = cornerIndex[point]!
            }
            cornersOfTile.append(ring)
            for index in 0..<6 {
                let pair = [ring[index], ring[(index + 1) % 6]].sorted()
                if let known = edgeIndex[pair] { sides[known] += 1 } else {
                    edgeIndex[pair] = ends.count
                    ends.append([pair[0], pair[1]])
                    sides.append(1)
                }
            }
        }
        var tilesOfCorner = [InlineArray<3, Int>](repeating: .init(repeating: -1), count: corners.count)
        for (tile, ring) in cornersOfTile.enumerated() {
            for index in 0..<6 {
                let corner = ring[index]
                for slot in 0..<3 where tilesOfCorner[corner][slot] == -1 {
                    tilesOfCorner[corner][slot] = tile
                    break
                }
            }
        }
        var edgesOfCorner = [InlineArray<3, Int>](repeating: .init(repeating: -1), count: corners.count)
        var nextToCorner = edgesOfCorner
        for (edge, pair) in ends.enumerated() {
            for side in 0..<2 {
                let corner = pair[side]
                for slot in 0..<3 where edgesOfCorner[corner][slot] == -1 {
                    edgesOfCorner[corner][slot] = edge
                    nextToCorner[corner][slot] = pair[1 - side]
                    break
                }
            }
        }
        // Anda pela margem a partir do canto mais ao norte, sem entrar na beira da lagoa.
        let lakeCorners = Set(lakes.flatMap { lake in Self.around.compactMap { cornerIndex[lake + $0] } })
        func isShore(_ edge: Int) -> Bool {
            sides[edge] == 1 && !(lakeCorners.contains(ends[edge][0]) && lakeCorners.contains(ends[edge][1]))
        }
        var shore: [Int] = []
        let start = corners.indices.min { (corners[$0].y, corners[$0].x) < (corners[$1].y, corners[$1].x) }!
        var corner = start
        repeat {
            for slot in 0..<3 {
                let edge = edgesOfCorner[corner][slot]
                guard edge >= 0, isShore(edge), shore.last != edge, !(shore.count > 1 && shore.first == edge) else { continue }
                shore.append(edge)
                corner = nextToCorner[corner][slot]
                break
            }
        } while corner != start

        self.tiles = tiles
        self.lakes = lakes
        self.corners = corners
        self.ends = ends
        self.cornersOfTile = cornersOfTile
        self.tilesOfCorner = tilesOfCorner
        self.edgesOfCorner = edgesOfCorner
        self.nextToCorner = nextToCorner
        self.shore = shore
    }

    func areNeighbors(_ a: Int, _ b: Int) -> Bool {
        let (x, y) = (abs(tiles[a].x - tiles[b].x), abs(tiles[a].y - tiles[b].y))
        return (x, y) == (2, 0) || (x, y) == (1, 3)
    }
}
