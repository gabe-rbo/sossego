import SuiteCore

/// O que chega à borda de uma peça.
public enum Terrain: UInt8, Codable, Sendable { case meadow = 1, trail, forest, river }

/// O que se disputa com bandeirinhas. No jardim só pousa o beija-flor.
public enum Landmark: Int, CaseIterable, Codable, Sendable {
    case trail, forest, lookout, meadow, garden

    /// Vale pelas peças em volta, e o beija-flor pode pousar ali.
    public var isNook: Bool { self == .lookout || self == .garden }
}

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

    /// Quantas há no jogo curto e no longo, sem a peça inicial. Quais entram depende também das opções.
    let short: Int
    let long: Int
    public let edges: [Terrain]
    /// Bordas por onde o rio passa, em bits. O rio não é de ninguém, mas separa os campos.
    public let river: UInt8
    /// Com jardins em jogo, esta peça entra no lugar de uma igual sem jardim: o tipo dela.
    let replaces: Int?
    /// Só entra com a opção de mais mata.
    let isExtraWoods: Bool
    /// Matas, trilhas, mirante ou jardim e campos, nesta ordem.
    public let segments: [Segment]
    /// Grupos de trechos que se tocam no meio da peça e juntos separam os campos.
    public let junctions: [[Int]]
    /// Trecho de mata ou trilha de cada borda, ou -1.
    let edgeSegment: [Int]
    /// Campo de cada metade de borda, ou -1.
    let halfSegment: [Int]
    /// Giros que dão desenhos diferentes.
    public let rotations: [Int]

    /// Posição do mirante ou do jardim em `segments`.
    public let nook: Int?

    public var hasLookout: Bool { nook.map { segments[$0].landmark == .lookout } ?? false }
    public var hasGarden: Bool { nook.map { segments[$0].landmark == .garden } ?? false }

    /// O rio sai do saco antes de tudo, e a lagoa sai depois do resto do rio.
    enum Phase: Int { case river, lake, land }
    var phase: Phase { river == 0 ? .land : river.nonzeroBitCount == 1 ? .lake : .river }

    /// - Parameters:
    ///   - forests: bordas de cada mata, como `"NE"`; cada `*` é um ipê.
    ///   - trails: bordas de cada trilha.
    ///   - river: bordas do rio; uma só é a nascente ou a lagoa.
    ///   - junctions: trechos que se tocam, pela posição em `forests + trails`.
    ///   - garden: a peça tem um jardim e entra no lugar de uma igual, deste tipo.
    private init(_ short: Int, _ long: Int, forests: [String] = [], trails: [String] = [], river: String = "",
                 junctions: [[Int]] = [], lookout: Bool = false, garden replaces: Int? = nil, isExtraWoods: Bool = false) {
        func mask(_ text: String) -> UInt8 {
            text.reduce(0) { mask, letter in "NESW".firstIndex(of: letter).map {
                mask | 1 << UInt8("NESW".distance(from: "NESW".startIndex, to: $0))
            } ?? mask }
        }
        let forestMasks = forests.map(mask), trailMasks = trails.map(mask), riverMask = mask(river)
        let lines = forestMasks + trailMasks
        var edges = [Terrain](repeating: .meadow, count: 4), edgeSegment = [Int](repeating: -1, count: 4)
        for (index, line) in lines.enumerated() {
            for edge in 0..<4 where line & (1 << edge) != 0 {
                precondition(edgeSegment[edge] == -1, "Dois trechos na mesma borda.")
                edges[edge] = index < forests.count ? .forest : .trail
                edgeSegment[edge] = index
            }
        }
        for edge in 0..<4 where riverMask & (1 << edge) != 0 {
            precondition(edgeSegment[edge] == -1, "O rio passa por uma borda ocupada.")
            edges[edge] = .river
        }
        var segments = lines.enumerated().map { index, line in
            Segment(landmark: index < forests.count ? .forest : .trail, edges: line, halves: 0, forests: [],
                    ipes: index < forests.count ? forests[index].count { $0 == "*" } : 0)
        }
        nook = lookout || replaces != nil ? segments.count : nil
        if nook != nil {
            segments.append(Segment(landmark: lookout ? .lookout : .garden, edges: 0, halves: 0, forests: [], ipes: 0))
        }

        // Duas metades de borda são do mesmo campo quando nenhum grupo de trechos ligados passa entre elas.
        let joined = Set(junctions.flatMap { $0 })
        let walls = lines.indices.filter { !joined.contains($0) }.map { lines[$0] }
            + junctions.map { $0.reduce(0) { $0 | lines[$1] } } + (riverMask == 0 ? [] : [riverMask])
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
        self.river = riverMask
        self.replaces = replaces
        self.isExtraWoods = isExtraWoods
        self.segments = segments
        self.junctions = junctions
        self.edgeSegment = edgeSegment
        self.halfSegment = halfSegment

        let ipes = forests.map { $0.count { $0 == "*" } }
        func look(_ rotation: Int) -> [[Int]] {
            let parts = lines.indices.map { [$0 < forests.count ? 1 + ipes[$0] : 0, Int(Self.turned(lines[$0], rotation))] }
                + (riverMask == 0 ? [] : [[-1, Int(Self.turned(riverMask, rotation))]])
            return parts.sorted { $0.lexicographicallyPrecedes($1) }
        }
        rotations = (0..<4).filter { rotation in !(0..<rotation).contains { look($0) == look(rotation) } }
    }

    /// Bordas em bits depois de girar a peça.
    static func turned(_ mask: UInt8, _ rotation: Int) -> UInt8 { (mask << rotation | mask >> (4 - rotation)) & 15 }

    /// O nosso conjunto: 48 peças no jogo curto e 84 no longo, mais a inicial. Depois delas vêm as das opções.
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

        // Com um jardim. Cada uma entra no lugar de uma igual, e o total não muda.
        Tile(1, 1, forests: ["N"], garden: 10),
        Tile(1, 1, forests: ["NE"], garden: 16),
        Tile(1, 2, trails: ["NS"], garden: 4),
        Tile(1, 2, trails: ["SW"], garden: 5),
        Tile(0, 1, forests: ["N", "E"], garden: 20),
        Tile(0, 1, forests: ["N", "S"], garden: 21),
        // Mais peças só de mata, estas sem ipês.
        Tile(2, 3, forests: ["NESW"], isExtraWoods: true),
        // O rio: a nascente começa na mesa e a lagoa o termina. Entre elas, dez peças.
        Tile(0, 0, river: "S"),
        Tile(1, 1, river: "N"),
        Tile(1, 1, river: "NS"),
        Tile(2, 2, river: "SW"),
        Tile(1, 1, river: "SW", garden: 44),
        Tile(1, 1, trails: ["EW"], river: "NS"),
        Tile(1, 1, forests: ["E"], river: "NS"),
        Tile(1, 1, forests: ["E", "W"], river: "NS"),
        Tile(1, 1, forests: ["NE*"], river: "SW"),
        Tile(1, 1, trails: ["NE"], river: "SW"),
        Tile(1, 1, forests: ["W"], trails: ["E"], river: "NS", junctions: [[0, 1]]),
        Tile(1, 1, forests: ["N", "E"], river: "SW"),
    ]

    /// Canto de mata com uma trilha em volta: dá para continuar de tudo.
    public static let start = 18
    /// Com o rio, é a nascente que começa na mesa.
    public static let spring = 41
}
