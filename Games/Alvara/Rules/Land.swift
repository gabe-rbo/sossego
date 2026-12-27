/// O terreno do município, em casas quadradas.
public enum Land {
    public static let width = 48, height = 32
    public static let count = width * height

    public static func position(_ cell: Int) -> (x: Int, y: Int) { (cell % width, cell / width) }
    public static func cell(_ x: Int, _ y: Int) -> Int? {
        0..<width ~= x && 0..<height ~= y ? y * width + x : nil
    }

    /// As quatro casas vizinhas: leste, sul, oeste e norte.
    static let neighbors: [[Int]] = (0..<count).map { cell in
        let (x, y) = position(cell)
        return [(1, 0), (0, 1), (-1, 0), (0, -1)].compactMap { Land.cell(x + $0.0, y + $0.1) }
    }

    /// Casas a até `radius` de distância em linha reta, com a distância arredondada para cima.
    static func disc(_ cell: Int, radius: Int, _ body: (_ cell: Int, _ distance: Int) -> Void) {
        let (x, y) = position(cell)
        for (dx, dy, distance) in discs[radius] {
            if let other = Land.cell(x + dx, y + dy) { body(other, distance) }
        }
    }

    private static let discs: [[(Int, Int, Int)]] = (0...10).map { radius in
        (-radius...radius).flatMap { dy in
            (-radius...radius).compactMap { dx in
                let square = dx * dx + dy * dy
                guard square <= radius * radius else { return nil }
                return (dx, dy, (0...radius).first { $0 * $0 >= square }!)
            }
        }
    }
}

public enum Ground: UInt8, Codable, Sendable {
    case plain, water, woods
}

/// O que ocupa uma casa.
public enum Block: UInt8, Codable, CaseIterable, Sendable {
    case empty, street, avenue, homes, shops, works, tower, coal, solar, park, school, clinic

    public var isRoad: Bool { self == .street || self == .avenue }
    /// Lotes, onde quem constrói são os moradores.
    public var isZone: Bool { self == .homes || self == .shops || self == .works }
    public var isService: Bool { self == .school || self == .clinic }

    public var price: Int {
        switch self {
        case .empty: 5
        case .street: 20
        case .avenue: 60
        case .homes, .shops, .works: 30
        case .tower: 600
        case .coal: 2500
        case .solar: 3200
        case .park: 200
        case .school: 2000
        case .clinic: 3500
        }
    }

    /// Custo por mês.
    public var upkeep: Int {
        switch self {
        case .empty, .homes, .shops, .works: 0
        case .street: 2
        case .avenue: 5
        case .tower: 30
        case .coal: 110
        case .solar: 60
        case .park: 8
        case .school: 120
        case .clinic: 200
        }
    }

    /// Alcance de quem atende as casas em volta.
    public var reach: Int {
        switch self {
        case .park: 4
        case .school: 9
        case .clinic: 10
        default: 0
        }
    }

    /// Quantas unidades de luz ou de água a obra fornece.
    public var supply: Int {
        switch self {
        case .coal: 160
        case .solar: 70
        case .tower: 130
        default: 0
        }
    }

    /// O marco que libera a obra.
    public var milestone: Int {
        switch self {
        case .avenue, .school: 1
        case .clinic, .solar: 2
        default: 0
        }
    }

    /// Moradores ou empregos de um lote, por nível.
    public func capacity(level: Int) -> Int {
        switch self {
        case .homes: [0, 8, 24, 60][level]
        case .shops: [0, 6, 16, 36][level]
        case .works: [0, 10, 22, 44][level]
        default: 0
        }
    }

    /// Luz e água que a casa gasta.
    public func use(level: Int) -> Int {
        isZone ? [0, 1, 3, 7][level] : isService ? 3 : 0
    }
}
