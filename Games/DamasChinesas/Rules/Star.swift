import SearchKit
import SuiteCore

/// Um conjunto de casas da estrela, um bit por casa.
public struct HoleSet: Hashable, Sendable, Sequence {
    public var bits: UInt128

    @inlinable public init(bits: UInt128 = 0) { self.bits = bits }
    public init(_ holes: some Sequence<Int>) {
        self.init()
        for hole in holes { insert(hole) }
    }

    @inlinable public var count: Int { bits.nonzeroBitCount }
    @inlinable public var isEmpty: Bool { bits == 0 }
    @inlinable public func contains(_ hole: Int) -> Bool { bits >> UInt128(hole) & 1 != 0 }
    @inlinable public mutating func insert(_ hole: Int) { bits |= 1 << UInt128(hole) }
    @inlinable public mutating func remove(_ hole: Int) { bits &= ~(1 << UInt128(hole)) }
    @inlinable public func isSubset(of other: HoleSet) -> Bool { bits & ~other.bits == 0 }
    @inlinable public static func & (a: Self, b: Self) -> Self { Self(bits: a.bits & b.bits) }
    @inlinable public static func | (a: Self, b: Self) -> Self { Self(bits: a.bits | b.bits) }
    @inlinable public static func - (a: Self, b: Self) -> Self { Self(bits: a.bits & ~b.bits) }

    /// Da menor casa para a maior.
    public struct Iterator: IteratorProtocol {
        @usableFromInline var rest: UInt128
        @inlinable init(rest: UInt128) { self.rest = rest }
        @inlinable public mutating func next() -> Int? {
            guard rest != 0 else { return nil }
            let hole = rest.trailingZeroBitCount
            rest &= rest &- 1
            return hole
        }
    }

    @inlinable public func makeIterator() -> Iterator { Iterator(rest: bits) }
}

/// A estrela de seis pontas com 121 casas, numeradas linha por linha, de cima para baixo.
///
/// As pontas vão de 0 a 5 no sentido do relógio, a partir da de baixo. Cada casa tem três coordenadas de soma zero;
/// girar um sexto de volta é trocá-las de lugar.
public enum Star {
    public struct Place: Hashable, Sendable {
        public let x, y, z: Int

        public init(x: Int, y: Int, z: Int) { (self.x, self.y, self.z) = (x, y, z) }

        /// Colunas de meia casa a partir do centro, e linhas para baixo.
        public var column: Int { x - y }
        public var row: Int { z }

        /// Um sexto de volta no sentido do relógio.
        var turned: Place { Place(x: -z, y: -x, z: -y) }
    }

    public static let count = 121
    public static let points = 6

    public static let places: [Place] = {
        var list: [Place] = []
        for z in -8...8 {
            for x in -8...8 {
                let y = -x - z
                if max(x, y, z) <= 4 || min(x, y, z) >= -4 { list.append(Place(x: x, y: y, z: z)) }
            }
        }
        return list.sorted { ($0.row, $0.column) < ($1.row, $1.column) }
    }()

    private static let indices = Dictionary(uniqueKeysWithValues: places.enumerated().map { ($1, $0) })

    public static func hole(at place: Place) -> Int? { indices[place] }

    /// `turns[k][casa]`: para onde vai a casa depois de `k` sextos de volta no sentido do relógio.
    public static let turns: [[Int]] = (0..<points).map { count in
        places.map { place in
            var place = place
            for _ in 0..<count { place = place.turned }
            return indices[place]!
        }
    }

    /// Vizinha em cada uma das seis direções, ou -1.
    static let neighbors: [[Int]] = places.map { place in
        [(1, -1, 0), (0, -1, 1), (-1, 0, 1), (-1, 1, 0), (0, 1, -1), (1, 0, -1)].map { x, y, z in
            indices[Place(x: place.x + x, y: place.y + y, z: place.z + z)] ?? -1
        }
    }

    /// Quantas linhas uma peça que saiu da ponta `k` já andou em direção à oposta, de 0 a 16.
    static let ranks: [[Int]] = (0..<points).map { point in
        (0..<count).map { 8 - places[turns[(points - point) % points][$0]].row }
    }

    /// Distância até o eixo da ponta `k`, em meias casas.
    static let drifts: [[Int]] = (0..<points).map { point in
        (0..<count).map { abs(places[turns[(points - point) % points][$0]].column) }
    }

    /// As casas da ponta `k` ocupadas por `pieces` peças: 10, a ponta inteira, ou 15, com mais uma linha.
    public static func corner(_ point: Int, pieces: Int = 10) -> HoleSet {
        HoleSet((0..<count).filter { hole in
            ranks[point][hole] < 4 || pieces == 15 && ranks[point][hole] == 4 && drifts[point][hole] <= 4
        })
    }

    /// O hexágono do meio.
    static let middle = HoleSet((0..<count).filter { hole in (0..<points).allSatisfy { ranks[$0][hole] >= 4 } })
}

/// As tabelas da estrela em memória fixa, para a busca não passar por vetores.
struct StarTables: @unchecked Sendable {
    static let shared = StarTables()

    /// Seis vizinhas por casa.
    let neighbors: UnsafePointer<Int8>
    /// 121 linhas por ponta.
    let ranks: UnsafePointer<Int8>
    /// 121 chaves por lugar à mesa.
    let keys: UnsafePointer<UInt64>

    private init() {
        func fixed<T>(_ values: [T]) -> UnsafePointer<T> {
            let memory = UnsafeMutablePointer<T>.allocate(capacity: values.count)
            memory.initialize(from: values, count: values.count)
            return UnsafePointer(memory)
        }
        neighbors = fixed(Star.neighbors.flatMap { $0 }.map(Int8.init))
        ranks = fixed(Star.ranks.flatMap { $0 }.map(Int8.init))
        keys = fixed((0..<Star.points * Star.count).map { mixKey(0x57A2, UInt64($0)) })
    }

    /// Onde uma peça que sai de `from` pode parar ou tomar impulso.
    ///
    /// - Parameters:
    ///   - occupied: as casas ocupadas, sem contar a própria peça.
    ///   - isLong: vale pular uma peça distante, caindo à mesma distância do outro lado.
    /// - Returns: as casas alcançadas com um passo e as alcançadas com pulos em sequência.
    @inline(__always)
    func reach(from: Int, occupied: UInt128, isLong: Bool) -> (steps: UInt128, hops: UInt128) {
        var steps: UInt128 = 0
        let row = neighbors + from * 6
        for direction in 0..<6 {
            let next = Int(row[direction])
            if next >= 0 { steps |= 1 << UInt128(next) }
        }
        steps &= ~occupied
        var seen: UInt128 = 1 << UInt128(from)
        var frontier = seen
        while frontier != 0 {
            let hole = frontier.trailingZeroBitCount
            frontier &= frontier &- 1
            for direction in 0..<6 {
                let landing = hop(from: hole, direction, occupied: occupied, isLong: isLong)
                guard landing >= 0 else { continue }
                let bit: UInt128 = 1 << UInt128(landing)
                if seen & bit == 0 {
                    seen |= bit
                    frontier |= bit
                }
            }
        }
        return (steps, seen & ~(1 << UInt128(from)))
    }

    /// Onde cai um pulo só, ou -1.
    @inline(__always)
    func hop(from hole: Int, _ direction: Int, occupied: UInt128, isLong: Bool) -> Int {
        var middle = Int(neighbors[hole * 6 + direction])
        var gap = 0
        while middle >= 0, occupied >> UInt128(middle) & 1 == 0 {
            guard isLong else { return -1 }
            middle = Int(neighbors[middle * 6 + direction])
            gap += 1
        }
        guard middle >= 0 else { return -1 }
        var landing = middle
        for _ in 0...gap {
            landing = Int(neighbors[landing * 6 + direction])
            guard landing >= 0, occupied >> UInt128(landing) & 1 == 0 else { return -1 }
        }
        return landing
    }
}
