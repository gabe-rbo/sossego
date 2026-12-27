import SuiteCore

public struct HoneycombOptions: Codable, Hashable, Sendable {
    public enum Length: String, CaseIterable, Codable, Sendable {
        case short, normal, long

        public var tiles: Int {
            switch self {
            case .short: 20
            case .normal: 35
            case .long: 55
            }
        }

        public var name: String {
            switch self {
            case .short: "Curta"
            case .normal: "Normal"
            case .long: "Longa"
            }
        }
    }

    public var length: Length

    public init(length: Length = .normal) {
        self.length = length
    }

    public var recordMode: String { length.rawValue }
}

public enum Terrain: Int, CaseIterable, Codable, Sendable {
    case meadow, forest, village, field, lake

    public var name: String {
        switch self {
        case .meadow: "campina"
        case .forest: "mata"
        case .village: "casario"
        case .field: "lavoura"
        case .lake: "lago"
        }
    }
}

/// Uma casa da grade de hexágonos, em coordenadas axiais: `q` cresce para o leste e `r`, para o sudeste.
public struct HexCell: Hashable, Codable, Sendable {
    public var q: Int
    public var r: Int

    public init(_ q: Int, _ r: Int) {
        self.q = q
        self.r = r
    }

    /// Leste, nordeste, noroeste, oeste, sudoeste e sudeste, nesta ordem.
    static let steps = [(1, 0), (1, -1), (0, -1), (-1, 0), (-1, 1), (0, 1)]

    public func neighbor(_ side: Int) -> HexCell {
        let step = Self.steps[side]
        return HexCell(q + step.0, r + step.1)
    }

    /// Passos até o meio.
    public var ring: Int { max(abs(q), abs(r), abs(q + r)) }
}

/// Um pedido preso a uma peça: levar um dos terrenos dela a um tanto de peças ligadas.
public struct Quest: Codable, Equatable, Sendable {
    public var terrain: Terrain
    public var target: Int
    public var isDone = false

    public init(terrain: Terrain, target: Int) {
        self.terrain = terrain
        self.target = target
    }
}

public struct HexTile: Codable, Equatable, Sendable {
    /// O terreno de cada lado, na ordem de `HexCell.steps`. Cada terreno ocupa lados seguidos.
    public var sides: [Terrain]
    public var quest: Quest?
    /// Os seis vizinhos combinam.
    public var isPerfect = false

    public init(sides: [Terrain], quest: Quest? = nil) {
        precondition(sides.count == 6, "Uma peça tem seis lados.")
        self.sides = sides
        self.quest = quest
    }

    /// Girada `turns` vezes no sentido do relógio.
    public func turned(_ turns: Int) -> HexTile {
        var tile = self
        tile.sides = (0..<6).map { sides[($0 + turns) % 6] }
        return tile
    }
}

public struct HexMove: Codable, Equatable, Sendable {
    public var cell: HexCell
    public var turns: Int

    public init(_ cell: HexCell, turns: Int = 0) {
        self.cell = cell
        self.turns = turns
    }
}

public struct HoneycombState: Codable, Equatable, Sendable {
    /// Até onde a paisagem pode crescer, em anéis a partir do meio.
    public static let radius = 14

    /// Na ordem em que foram postas.
    public var cells: [HexCell]
    /// Uma peça por casa, na mesma ordem.
    public var tiles: [HexTile]
    /// Peças que ainda se pode pôr, contando a da vez.
    public var remaining: Int
    /// A peça da vez e a seguinte.
    public var queue: [HexTile]
    public var score = 0
    var random: SeededGenerator

    public init(tiles placed: [(HexCell, HexTile)], queue: [HexTile], remaining: Int, seed: UInt64 = 0) {
        cells = placed.map(\.0)
        tiles = placed.map(\.1)
        self.queue = queue
        self.remaining = remaining
        random = SeededGenerator(seed: seed)
    }

    public func tile(at cell: HexCell) -> HexTile? {
        cells.firstIndex(of: cell).map { tiles[$0] }
    }

    /// A peça da vez, ou `nil` se acabaram.
    public var current: HexTile? { remaining > 0 ? queue.first : nil }

    /// Casas livres encostadas na paisagem, numa ordem fixa.
    public var openCells: [HexCell] {
        var seen = Set(cells)
        var open: [HexCell] = []
        for cell in cells {
            for side in 0..<6 {
                let other = cell.neighbor(side)
                if other.ring <= Self.radius, seen.insert(other).inserted { open.append(other) }
            }
        }
        return open
    }
}
