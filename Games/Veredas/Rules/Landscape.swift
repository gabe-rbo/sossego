import SuiteCore

/// As peças na mesa e as regiões que elas formam.
///
/// Trechos vizinhos do mesmo terreno se juntam em regiões por conjuntos disjuntos. Só as peças e as bandeirinhas
/// são gravadas; o resto é refeito ao abrir.
public struct Landscape: Equatable, Sendable {
    public struct Placed: Codable, Equatable, Sendable {
        public let point: GridPoint
        public let kind: Int
        /// Quartos de volta no sentido horário.
        public let rotation: Int

        public var tile: Tile { Tile.all[kind] }
        public func terrain(_ edge: Int) -> Terrain { tile.edges[(edge - rotation) & 3] }
    }

    /// Uma região inteira. Só a raiz de cada conjunto tem os valores certos.
    struct Region: Equatable, Sendable {
        var landmark: Landmark
        /// Bordas que ainda não encontraram uma peça vizinha.
        var open: Int
        var ipes: Int
        /// Peças da região, em bits: uma peça que aparece duas vezes conta uma só.
        var tiles: UInt128
        /// Bandeirinhas de cada jogador, oito bits para cada um.
        var flags: UInt64

        var size: Int { tiles.nonzeroBitCount }

        /// Quem tem mais bandeirinhas, em bits. Vazio se não há nenhuma.
        var winners: Int {
            var best: UInt64 = 1, winners = 0
            for player in 0..<5 {
                let count = flags >> (player * 8) & 0xFF
                if count > best { (best, winners) = (count, 1 << player) } else if count == best { winners |= 1 << player }
            }
            return winners
        }
    }

    /// Onde o rio ainda vai continuar.
    public struct Mouth: Equatable, Sendable {
        public let point: GridPoint
        /// Para que lado a água corre, como em `GridDirection`.
        let heading: Int
        /// A última curva: 1 para a direita, 3 para a esquerda, 0 se ainda não houve.
        let bend: Int
    }

    public private(set) var tiles: [Placed] = []
    /// `nil` sem rio, ou quando ele já chegou à lagoa.
    public private(set) var mouth: Mouth?
    /// Jogador com a bandeirinha em cada trecho, ou -1.
    private(set) var owners: [Int8] = []
    /// Primeiro trecho de cada peça.
    private(set) var offsets: [Int] = []
    private var parents: [Int16] = []
    private(set) var regions: [Region] = []

    // Grade que cresce quando uma peça chega perto da beira.
    private(set) var origin = GridPoint(0, 0)
    private(set) var rows = 0
    private(set) var columns = 0
    private(set) var grid: [Int16] = []

    public init() {}

    // MARK: Consulta

    func cell(_ point: GridPoint) -> Int { (point.row - origin.row) * columns + point.column - origin.column }

    /// Índice da peça em uma casa.
    public func index(at point: GridPoint) -> Int? {
        let row = point.row - origin.row, column = point.column - origin.column
        guard row >= 0, row < rows, column >= 0, column < columns else { return nil }
        let value = grid[row * columns + column]
        return value < 0 ? nil : Int(value)
    }

    public func root(_ segment: Int) -> Int {
        var segment = segment
        while Int(parents[segment]) != segment { segment = Int(parents[segment]) }
        return segment
    }

    public func segmentID(tile: Int, _ local: Int) -> Int { offsets[tile] + local }

    /// Jogador com bandeirinha em um trecho de uma peça.
    public func owner(tile: Int, _ local: Int) -> Int? {
        let owner = owners[offsets[tile] + local]
        return owner < 0 ? nil : Int(owner)
    }

    /// Peças da região a que um trecho pertence.
    public func tiles(inRegionOf segment: Int) -> [Int] {
        let bits = regions[root(segment)].tiles
        return tiles.indices.filter { bits & (1 << UInt128($0)) != 0 }
    }

    /// O terreno exigido em cada borda de uma casa, três bits por borda; zero onde não há vizinha.
    func demand(at point: GridPoint) -> Int {
        var demand = 0
        for edge in 0..<4 {
            if let index = index(at: point.moved(GridDirection(rawValue: edge)!)) {
                demand |= Int(tiles[index].terrain((edge + 2) & 3).rawValue) << (edge * 3)
            }
        }
        return demand
    }

    static func fits(_ kind: Int, _ rotation: Int, demand: Int) -> Bool {
        let edges = Tile.all[kind].edges
        for edge in 0..<4 {
            let wanted = demand >> (edge * 3) & 7
            if wanted != 0, wanted != Int(edges[(edge - rotation) & 3].rawValue) { return false }
        }
        return true
    }

    /// Se a peça pode ficar em uma casa vazia, com este giro. Enquanto o rio corre, só ele continua, e cada curva vira
    /// para o lado contrário da anterior: assim ele nunca volta sobre si mesmo.
    func accepts(_ kind: Int, _ rotation: Int, at point: GridPoint, demand: Int) -> Bool {
        let river = Tile.all[kind].river
        guard let mouth else { return river == 0 && demand != 0 && Self.fits(kind, rotation, demand: demand) }
        guard river != 0, point == mouth.point, Self.fits(kind, rotation, demand: demand) else { return false }
        let bend = Self.bend(river, rotation, heading: mouth.heading)
        return bend == nil || bend == 0 || bend != mouth.bend
    }

    /// Quanto a água vira ao passar pela peça: 0 em frente, 1 à direita, 3 à esquerda, `nil` se acaba ali.
    private static func bend(_ river: UInt8, _ rotation: Int, heading: Int) -> Int? {
        let exits = Tile.turned(river, rotation) & ~(1 << UInt8((heading + 2) & 3))
        return exits == 0 ? nil : (exits.trailingZeroBitCount - heading) & 3
    }

    /// Casas vazias que encostam em alguma peça, linha por linha.
    public var frontier: [GridPoint] {
        if let mouth { return [mouth.point] }
        var result: [GridPoint] = []
        for row in 0..<rows {
            for column in 0..<columns where grid[row * columns + column] < 0 {
                if (row > 0 && grid[(row - 1) * columns + column] >= 0)
                    || (row + 1 < rows && grid[(row + 1) * columns + column] >= 0)
                    || (column > 0 && grid[row * columns + column - 1] >= 0)
                    || (column + 1 < columns && grid[row * columns + column + 1] >= 0) {
                    result.append(GridPoint(row + origin.row, column + origin.column))
                }
            }
        }
        return result
    }

    /// Giros em que a peça cabe em uma casa vazia que encosta em outra peça.
    public func rotations(of kind: Int, at point: GridPoint) -> [Int] {
        guard index(at: point) == nil else { return [] }
        let demand = demand(at: point)
        guard demand != 0 else { return [] }
        return Tile.all[kind].rotations.filter { accepts(kind, $0, at: point, demand: demand) }
    }

    /// Todos os lugares em que a peça cabe.
    public func places(for kind: Int) -> [(point: GridPoint, rotations: [Int])] {
        frontier.compactMap { point in
            let rotations = rotations(of: kind, at: point)
            return rotations.isEmpty ? nil : (point, rotations)
        }
    }

    public func canPlace(_ kind: Int) -> Bool {
        frontier.contains { !rotations(of: kind, at: $0).isEmpty }
    }

    /// Trechos de uma peça já posta cujas regiões não têm bandeirinha de ninguém.
    public func claimable(tile: Int) -> [Int] {
        tiles[tile].tile.segments.indices.filter { regions[root(offsets[tile] + $0)].flags == 0 }
    }

    /// Casas preenchidas em volta de um mirante ou jardim, contando a dele.
    func surroundings(of tile: Int) -> Int {
        let point = tiles[tile].point
        var count = 0
        for row in -1...1 {
            for column in -1...1 where index(at: GridPoint(point.row + row, point.column + column)) != nil { count += 1 }
        }
        return count
    }

    /// A peça a que um trecho pertence.
    func tile(of segment: Int) -> Int { offsets.lastIndex { $0 <= segment }! }

    /// Se uma região não pode mais crescer. Campos nunca se fecham.
    func isComplete(_ root: Int, tile: Int) -> Bool {
        switch regions[root].landmark {
        case .trail, .forest: regions[root].open == 0
        case .lookout, .garden: surroundings(of: tile) == 9
        case .meadow: false
        }
    }

    /// Para cada campo com bandeirinha, as matas fechadas em que ele encosta: `campo << 16 | mata`, sem repetir.
    func meadowBorders(where accepts: (Region) -> Bool) -> [Int] {
        var pairs: [Int] = []
        for (index, placed) in tiles.enumerated() {
            let offset = offsets[index], segments = placed.tile.segments
            for local in segments.indices where !segments[local].forests.isEmpty {
                let field = root(offset + local)
                guard regions[field].flags != 0 else { continue }
                for forest in segments[local].forests {
                    let forest = root(offset + forest)
                    if accepts(regions[forest]) { pairs.append(field << 16 | forest) }
                }
            }
        }
        pairs.sort()
        var last = -1
        return pairs.filter { pair in
            defer { last = pair }
            return pair != last
        }
    }

    // MARK: Mudança

    /// Põe uma peça que cabe. Devolve o índice dela.
    @discardableResult
    mutating func place(_ kind: Int, at point: GridPoint, rotation: Int) -> Int {
        makeRoom(for: point)
        let index = tiles.count, placed = Placed(point: point, kind: kind, rotation: rotation)
        let tile = placed.tile, offset = parents.count
        tiles.append(placed)
        offsets.append(offset)
        grid[cell(point)] = Int16(index)
        for segment in tile.segments {
            parents.append(Int16(parents.count))
            owners.append(-1)
            regions.append(Region(landmark: segment.landmark, open: segment.edges.nonzeroBitCount, ipes: segment.ipes,
                                  tiles: 1 << UInt128(index), flags: 0))
        }
        if tile.river != 0 {
            let heading = mouth?.heading ?? (Tile.turned(tile.river, rotation).trailingZeroBitCount)
            // A nascente só tem a saída.
            let bend = mouth == nil ? 0 : Self.bend(tile.river, rotation, heading: heading)
            mouth = bend.map { bend in
                let next = (heading + bend) & 3
                return Mouth(point: point.moved(GridDirection(rawValue: next)!), heading: next,
                             bend: bend == 0 ? mouth?.bend ?? 0 : bend)
            }
        }
        for edge in 0..<4 {
            guard let other = self.index(at: point.moved(GridDirection(rawValue: edge)!)) else { continue }
            let mine = (edge - rotation) & 3
            let theirs = (edge + 2 - tiles[other].rotation) & 3
            let neighbor = tiles[other].tile
            if tile.edgeSegment[mine] >= 0 {
                let joined = join(offset + tile.edgeSegment[mine], offsets[other] + neighbor.edgeSegment[theirs])
                regions[joined].open -= 2
            }
            if tile.edges[mine] != .forest {
                // Vistas dos dois lados, as metades da borda aparecem em ordem trocada.
                for half in 0..<2 {
                    join(offset + tile.halfSegment[mine * 2 + half],
                         offsets[other] + neighbor.halfSegment[theirs * 2 + 1 - half])
                }
            }
        }
        return index
    }

    @discardableResult
    private mutating func join(_ a: Int, _ b: Int) -> Int {
        var a = root(a), b = root(b)
        guard a != b else { return a }
        if regions[a].size < regions[b].size { swap(&a, &b) }
        parents[b] = Int16(a)
        regions[a].open += regions[b].open
        regions[a].ipes += regions[b].ipes
        regions[a].tiles |= regions[b].tiles
        regions[a].flags += regions[b].flags
        // Só a raiz conta. Zerado, o que sobra é igual ao de uma paisagem refeita a partir do arquivo.
        regions[b].flags = 0
        return a
    }

    mutating func claim(_ segment: Int, by player: Int) {
        owners[segment] = Int8(player)
        regions[root(segment)].flags += 1 << UInt64(player * 8)
    }

    /// Tira as bandeirinhas de uma região e devolve quantas eram de cada jogador.
    mutating func clearFlags(of region: Int) -> UInt64 {
        let flags = regions[region].flags
        guard flags != 0 else { return 0 }
        for segment in owners.indices where owners[segment] >= 0 && root(segment) == region { owners[segment] = -1 }
        regions[region].flags = 0
        return flags
    }

    private mutating func makeRoom(for point: GridPoint) {
        let margin = 2
        if rows > 0, point.row - margin >= origin.row, point.row + margin < origin.row + rows,
           point.column - margin >= origin.column, point.column + margin < origin.column + columns { return }
        let step = 6
        let old = (origin, rows, columns, grid)
        let top = rows == 0 ? point.row - step : min(origin.row, point.row - step)
        let left = rows == 0 ? point.column - step : min(origin.column, point.column - step)
        let bottom = rows == 0 ? point.row + step : max(origin.row + rows - 1, point.row + step)
        let right = rows == 0 ? point.column + step : max(origin.column + columns - 1, point.column + step)
        origin = GridPoint(top, left)
        (rows, columns) = (bottom - top + 1, right - left + 1)
        grid = Array(repeating: -1, count: rows * columns)
        for row in 0..<old.1 {
            for column in 0..<old.2 {
                grid[cell(GridPoint(row + old.0.row, column + old.0.column))] = old.3[row * old.2 + column]
            }
        }
    }
}

extension Landscape: Codable {
    private struct Record: Codable {
        var tiles: [Placed]
        /// Trecho e jogador de cada bandeirinha.
        var flags: [[Int]]
    }

    public init(from decoder: any Decoder) throws {
        let record = try Record(from: decoder)
        self.init()
        func check(_ condition: Bool) throws {
            guard condition else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Paisagem impossível."))
            }
        }
        try check(record.tiles.count <= 128)
        for placed in record.tiles {
            try check(Tile.all.indices.contains(placed.kind) && (0..<4).contains(placed.rotation)
                && abs(placed.point.row) < 200 && abs(placed.point.column) < 200 && index(at: placed.point) == nil
                && (tiles.isEmpty
                    ? [Tile.start, Tile.spring].contains(placed.kind)
                    : accepts(placed.kind, placed.rotation, at: placed.point, demand: demand(at: placed.point))))
            place(placed.kind, at: placed.point, rotation: placed.rotation)
        }
        for flag in record.flags {
            try check(flag.count == 2 && owners.indices.contains(flag[0]) && (0..<5).contains(flag[1])
                && owners[flag[0]] < 0)
            claim(flag[0], by: flag[1])
        }
    }

    public func encode(to encoder: any Encoder) throws {
        try Record(tiles: tiles, flags: owners.indices.filter { owners[$0] >= 0 }.map { [$0, Int(owners[$0])] })
            .encode(to: encoder)
    }
}
