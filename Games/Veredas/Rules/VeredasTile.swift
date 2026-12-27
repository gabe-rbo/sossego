import SuiteCore

/// O que chega à borda de uma peça.
public enum Terrain: UInt8, Codable, Sendable { case meadow = 1, trail, forest }

/// O que se disputa com bandeirinhas.
public enum Landmark: Int, CaseIterable, Codable, Sendable { case trail, forest, lookout, meadow }

/// Um tipo de peça, na posição sem giro.
///
/// As bordas seguem `GridDirection`: norte, leste, sul, oeste. Cada borda tem duas metades, contadas no sentido
/// horário a partir do canto noroeste: 0 e 1 no norte, 2 e 3 no leste, 4 e 5 no sul, 6 e 7 no oeste. É com elas
/// que se sabe de que lado de uma trilha fica cada campo.
public struct Tile: Sendable {
    public struct Segment: Sendable, Equatable {
        public let landmark: Landmark
        /// Bordas que o trecho alcança, em bits. Campos usam `halves`.
        public let edges: UInt8
        /// Metades de borda que o campo alcança, em bits.
        public let halves: UInt8
        /// Matas desta peça em que o campo encosta.
        public let forests: [Int]
        public let ipes: Int

        public func reaches(_ edge: Int) -> Bool { edges & (1 << edge) != 0 }
    }

    /// Quantas há no jogo curto e no longo, sem a peça inicial.
    public let short: Int
    public let long: Int
    public let edges: [Terrain]
    /// Matas, trilhas, mirante e campos, nesta ordem.
    public let segments: [Segment]
    /// Grupos de trechos que se tocam no meio da peça e juntos separam os campos.
    public let junctions: [[Int]]
    /// Trecho de mata ou trilha de cada borda, ou -1.
    let edgeSegment: [Int]
    /// Campo de cada metade de borda, ou -1.
    let halfSegment: [Int]
    /// Giros que dão desenhos diferentes.
    public let rotations: [Int]

    public var hasLookout: Bool { segments.contains { $0.landmark == .lookout } }

    /// - Parameters:
    ///   - forests: bordas de cada mata, como `"NE"`; cada `*` é um ipê.
    ///   - trails: bordas de cada trilha.
    ///   - junctions: trechos que se tocam, pela posição em `forests + trails`.
    private init(_ short: Int, _ long: Int, forests: [String] = [], trails: [String] = [],
                 junctions: [[Int]] = [], lookout: Bool = false) {
        func mask(_ text: String) -> UInt8 {
            text.reduce(0) { mask, letter in "NESW".firstIndex(of: letter).map {
                mask | 1 << UInt8("NESW".distance(from: "NESW".startIndex, to: $0))
            } ?? mask }
        }
        let forestMasks = forests.map(mask), trailMasks = trails.map(mask)
        let lines = forestMasks + trailMasks
        var edges = [Terrain](repeating: .meadow, count: 4), edgeSegment = [Int](repeating: -1, count: 4)
        for (index, line) in lines.enumerated() {
            for edge in 0..<4 where line & (1 << edge) != 0 {
                precondition(edgeSegment[edge] == -1, "Dois trechos na mesma borda.")
                edges[edge] = index < forests.count ? .forest : .trail
                edgeSegment[edge] = index
            }
        }
        var segments = lines.enumerated().map { index, line in
            Segment(landmark: index < forests.count ? .forest : .trail, edges: line, halves: 0, forests: [],
                    ipes: index < forests.count ? forests[index].count { $0 == "*" } : 0)
        }
        if lookout { segments.append(Segment(landmark: .lookout, edges: 0, halves: 0, forests: [], ipes: 0)) }

        // Duas metades de borda são do mesmo campo quando nenhum grupo de trechos ligados passa entre elas.
        let joined = Set(junctions.flatMap { $0 })
        let walls = lines.indices.filter { !joined.contains($0) }.map { lines[$0] }
            + junctions.map { $0.reduce(0) { $0 | lines[$1] } }
        func sector(_ half: Int, _ wall: UInt8) -> Int {
            // Quantas bordas da parede ficaram para trás, dando a volta. O meio da borda é onde a trilha passa.
            let passed = (0..<4).count { wall & (1 << $0) != 0 && half > $0 * 2 }
            return passed % max(1, wall.nonzeroBitCount)
        }
        var halfSegment = [Int](repeating: -1, count: 8)
        var fields: [(sectors: [Int], halves: UInt8)] = []
        for half in 0..<8 where edges[half / 2] != .forest {
            let sectors = walls.map { sector(half, $0) }
            if let found = fields.firstIndex(where: { $0.sectors == sectors }) {
                fields[found].halves |= 1 << half
                halfSegment[half] = segments.count + found
            } else {
                halfSegment[half] = segments.count + fields.count
                fields.append((sectors, 1 << half))
            }
        }
        for field in fields {
            // Um campo encosta na mata quando nenhuma outra parede passa entre os dois.
            let near = forests.indices.filter { forest in
                walls.indices.allSatisfy { wall in
                    walls[wall] & forestMasks[forest] != 0
                        || sector(forestMasks[forest].trailingZeroBitCount * 2, walls[wall]) == field.sectors[wall]
                }
            }
            segments.append(Segment(landmark: .meadow, edges: 0, halves: field.halves, forests: near, ipes: 0))
        }
        self.short = short
        self.long = long
        self.edges = edges
        self.segments = segments
        self.junctions = junctions
        self.edgeSegment = edgeSegment
        self.halfSegment = halfSegment

        func turned(_ mask: UInt8, _ rotation: Int) -> UInt8 { (mask << rotation | mask >> (4 - rotation)) & 15 }
        let ipes = forests.map { $0.count { $0 == "*" } }
        func look(_ rotation: Int) -> [[Int]] {
            let parts = lines.indices.map { [$0 < forests.count ? 1 + ipes[$0] : 0, Int(turned(lines[$0], rotation))] }
            return parts.sorted { $0.lexicographicallyPrecedes($1) }
        }
        rotations = (0..<4).filter { rotation in !(0..<rotation).contains { look($0) == look(rotation) } }
    }

    /// O nosso conjunto: 48 peças no jogo curto e 84 no longo, mais a inicial.
    public static let all: [Tile] = [
        // Mirantes.
        Tile(1, 3, lookout: true),
        Tile(2, 3, trails: ["S"], lookout: true),
        Tile(1, 2, trails: ["E", "W"], junctions: [[0, 1]], lookout: true),
        Tile(1, 2, forests: ["N"], lookout: true),
        // Trilhas no campo.
        Tile(4, 6, trails: ["NS"]),
        Tile(4, 7, trails: ["SW"]),
        Tile(2, 3, trails: ["E", "S", "W"], junctions: [[0, 1, 2]]),
        Tile(1, 1, trails: ["N", "E", "S", "W"], junctions: [[0, 1, 2, 3]]),
        // A pinguela: uma trilha passa por cima da outra sem cruzar.
        Tile(2, 3, trails: ["NS", "EW"]),
        // Fim de trilha, em um rancho.
        Tile(1, 2, trails: ["S"]),
        // Beiras de mata.
        Tile(2, 3, forests: ["N"]),
        Tile(2, 4, forests: ["N"], trails: ["EW"]),
        Tile(2, 3, forests: ["N"], trails: ["ES"]),
        Tile(2, 3, forests: ["N"], trails: ["SW"]),
        Tile(1, 2, forests: ["N"], trails: ["E", "S", "W"], junctions: [[1, 2, 3]]),
        // A trilha entra na mata.
        Tile(2, 3, forests: ["N"], trails: ["S"], junctions: [[0, 1]]),
        // Cantos de mata.
        Tile(2, 3, forests: ["NE"]),
        Tile(1, 2, forests: ["NE*"]),
        Tile(2, 3, forests: ["NE"], trails: ["SW"]),
        Tile(1, 2, forests: ["NE*"], trails: ["SW"]),
        // Duas ou três matas separadas.
        Tile(1, 2, forests: ["N", "E"]),
        Tile(1, 2, forests: ["N", "S"]),
        Tile(1, 2, forests: ["N", "S"], trails: ["EW"]),
        Tile(1, 2, forests: ["N", "E"], trails: ["SW"]),
        Tile(1, 2, forests: ["NE", "S"]),
        Tile(1, 1, forests: ["N", "E", "W"]),
        // Faixas de mata.
        Tile(1, 2, forests: ["NS"]),
        Tile(0, 1, forests: ["NS*"]),
        Tile(1, 2, forests: ["NS"], trails: ["E"], junctions: [[0, 1]]),
        // Mata fechada.
        Tile(2, 3, forests: ["NEW"]),
        Tile(0, 1, forests: ["NEW*"]),
        Tile(1, 2, forests: ["NEW"], trails: ["S"], junctions: [[0, 1]]),
        Tile(0, 1, forests: ["NEW*"], trails: ["S"], junctions: [[0, 1]]),
        Tile(1, 1, forests: ["NESW**"]),
    ]

    /// Canto de mata com uma trilha em volta: dá para continuar de tudo.
    public static let start = 18

}
