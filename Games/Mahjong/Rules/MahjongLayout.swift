/// O lugar de uma peça. `x` e `y` contam meias peças, então uma peça ocupa as casas `x`, `x + 1` e `y`, `y + 1`.
/// `z` é a camada, a partir de zero.
public struct MahjongSpot: Hashable, Sendable {
    public let x: Int
    public let y: Int
    public let z: Int

    public init(_ x: Int, _ y: Int, _ z: Int) {
        (self.x, self.y, self.z) = (x, y, z)
    }

    /// Se as duas peças dividem alguma área, vistas de cima.
    public func overlaps(_ other: MahjongSpot) -> Bool {
        abs(x - other.x) < 2 && abs(y - other.y) < 2
    }
}

/// Uma disposição das peças. Os desenhos são nossos.
public enum MahjongLayout: String, Codable, Hashable, CaseIterable, Sendable {
    case steps, fortress, tortoise, butterfly, pyramid, bridges, mountain

    public var title: String {
        switch self {
        case .steps: "Degraus"
        case .fortress: "Fortaleza"
        case .tortoise: "Jabuti"
        case .butterfly: "Borboleta"
        case .pyramid: "Pirâmide"
        case .bridges: "Pontes"
        case .mountain: "Montanha"
        }
    }

    /// As posições, sempre na mesma ordem: a jogada e a partida salva usam o índice.
    public var spots: [MahjongSpot] { geometry.spots }

    public var tileCount: Int { geometry.spots.count }

    var geometry: MahjongGeometry { MahjongGeometry.all[self]! }

    /// Uma fileira: `count` peças lado a lado, a partir de `x`.
    private typealias Row = (y: Int, x: Int, count: Int)

    private var layers: [[Row]] {
        /// Fileiras iguais em várias alturas.
        func block(_ ys: [Int], x: Int, _ count: Int) -> [Row] { ys.map { ($0, x, count) } }
        switch self {
        case .steps:
            return [
                block([0, 2, 4, 6, 8, 10], x: 0, 8),
                block([2, 4, 6, 8], x: 2, 6),
            ]
        case .fortress:
            let sides = block([2, 4, 6, 8, 10, 12], x: 0, 1) + block([2, 4, 6, 8, 10, 12], x: 22, 1)
            let corners = block([0, 14], x: 0, 1) + block([0, 14], x: 22, 1)
            return [
                block([0, 14], x: 0, 12) + sides + block([6, 8], x: 8, 4),
                block([0, 14], x: 0, 12) + block([6, 8], x: 8, 4),
                corners + block([7], x: 8, 4),
            ]
        case .tortoise:
            let legs = block([0, 14], x: 4, 2) + block([0, 14], x: 16, 2)
            return [
                legs + block([2, 4, 6, 8, 10, 12], x: 4, 8) + [(7, 0, 2), (7, 20, 2)],
                block([4, 6, 8, 10], x: 6, 6),
                block([6, 8], x: 8, 4),
                block([6, 8], x: 10, 2),
            ]
        case .butterfly:
            /// Uma asa e o espelho dela.
            func wings(_ rows: [Row]) -> [Row] { rows + rows.map { ($0.y, 24 - $0.x - 2 * $0.count, $0.count) } }
            let outline = [3, 4, 5, 3, 3, 5, 4, 3].enumerated().map { (y: 2 * $0.offset, x: 0, count: $0.element) }
            return [
                wings(outline) + block([2, 4, 6, 8, 10, 12], x: 11, 1),
                wings([(2, 2, 2), (4, 2, 3), (10, 2, 3), (12, 2, 2)]) + block([4, 6, 8, 10], x: 11, 1),
                wings([(3, 3, 1), (11, 3, 1)]) + block([6, 8], x: 11, 1),
            ]
        case .pyramid:
            return [
                block([0, 2, 4, 6, 8, 10], x: 0, 10),
                block([2, 4, 6, 8], x: 2, 8),
                block([4, 6], x: 4, 6),
            ]
        case .bridges:
            let tall = [0, 2, 4, 6, 8, 10, 12, 14]
            return [
                block(tall, x: 0, 4) + block(tall, x: 16, 4) + block([6, 8], x: 8, 4),
                block([2, 4, 6, 8, 10, 12], x: 2, 2) + block([2, 4, 6, 8, 10, 12], x: 18, 2) + block([7], x: 8, 4),
                block([4, 6, 8, 10], x: 2, 2) + block([4, 6, 8, 10], x: 18, 2),
            ]
        case .mountain:
            return [
                block([0, 2, 4, 6, 8, 10, 12], x: 0, 12),
                block([2, 4, 6, 8, 10], x: 4, 8),
                block([4, 6, 8], x: 6, 6),
                block([6], x: 10, 2),
            ]
        }
    }

    fileprivate func makeSpots() -> [MahjongSpot] {
        layers.enumerated().flatMap { z, rows in
            rows.flatMap { row in (0..<row.count).map { MahjongSpot(row.x + 2 * $0, row.y, z) } }
        }
    }
}

/// Quem cobre e quem encosta em quem. É calculado uma vez para cada disposição.
struct MahjongGeometry: Sendable {
    let spots: [MahjongSpot]
    /// As peças da camada de cima que cobrem cada uma, mesmo em parte.
    let above: [[Int]]
    let left: [[Int]]
    let right: [[Int]]

    static let all: [MahjongLayout: MahjongGeometry] = Dictionary(
        uniqueKeysWithValues: MahjongLayout.allCases.map { ($0, MahjongGeometry($0.makeSpots())) })

    private init(_ spots: [MahjongSpot]) {
        self.spots = spots
        above = spots.map { spot in
            spots.indices.filter { spots[$0].z == spot.z + 1 && spots[$0].overlaps(spot) }
        }
        func side(_ offset: Int) -> [[Int]] {
            spots.map { spot in
                spots.indices.filter {
                    spots[$0].z == spot.z && spots[$0].x == spot.x + offset && abs(spots[$0].y - spot.y) < 2
                }
            }
        }
        left = side(-2)
        right = side(2)
    }

    /// Livre: nada em cima e pelo menos um lado aberto.
    func isFree(_ index: Int, present: (Int) -> Bool) -> Bool {
        present(index) && !above[index].contains(where: present)
            && (!left[index].contains(where: present) || !right[index].contains(where: present))
    }
}
