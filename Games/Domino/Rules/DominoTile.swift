/// Uma peça do dominó de 28, da branca (0-0) à carroça de sena (6-6).
public struct DominoTile: Codable, Hashable, Comparable, Sendable {
    public let low: Int
    public let high: Int

    public init(_ a: Int, _ b: Int) {
        precondition((0...6).contains(a) && (0...6).contains(b))
        (low, high) = (min(a, b), max(a, b))
    }

    /// Todas, em ordem de `index`.
    public static let all: [DominoTile] = (0...6).flatMap { high in (0...high).map { DominoTile($0, high) } }

    /// A posição em `all`.
    var index: Int { high * (high + 1) / 2 + low }
    public var isDouble: Bool { low == high }
    public var pips: Int { low + high }
    public func has(_ number: Int) -> Bool { low == number || high == number }

    /// O número do outro lado.
    func other(than number: Int) -> Int { low == number ? high : low }

    /// Da mais leve para a mais pesada.
    public static func < (a: Self, b: Self) -> Bool { (a.pips, a.high) < (b.pips, b.high) }

    public init(from decoder: any Decoder) throws {
        let index = try decoder.singleValueContainer().decode(Int.self)
        guard Self.all.indices.contains(index) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Peça inexistente"))
        }
        self = Self.all[index]
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(index)
    }
}

/// As pontas da mesa.
public enum DominoEnd: String, CaseIterable, Codable, Hashable, Sendable {
    case left, right
}

/// A fila de peças na mesa.
public struct DominoLine: Codable, Hashable, Sendable {
    /// Uma peça já virada para o lado em que foi posta.
    public struct Placed: Codable, Hashable, Sendable {
        public let tile: DominoTile
        /// O número que ficou virado para a esquerda.
        public let left: Int
        public let seat: Int
        public var right: Int { tile.other(than: left) }
    }

    /// Da ponta esquerda para a direita.
    public internal(set) var placed: [Placed] = []
    /// Posição da peça que abriu a rodada dentro de `placed`.
    public private(set) var firstIndex = 0

    public var isEmpty: Bool { placed.isEmpty }
    public var left: Int? { placed.first?.left }
    public var right: Int? { placed.last?.right }

    /// A soma das pontas. Uma carroça na ponta conta os dois lados.
    public var endsSum: Int {
        guard let first = placed.first, let last = placed.last else { return 0 }
        if placed.count == 1 { return first.tile.pips }
        return first.left * (first.tile.isDouble ? 2 : 1) + last.right * (last.tile.isDouble ? 2 : 1)
    }

    /// Os pontos que estas pontas dão quando valem de cinco em cinco.
    var endsPoints: Int { endsSum % 5 == 0 ? endsSum : 0 }

    public func number(at end: DominoEnd) -> Int? { end == .left ? left : right }

    /// Na mesa vazia vale qualquer peça, e só por um dos lados, para não haver duas jogadas iguais.
    public func fits(_ tile: DominoTile, _ end: DominoEnd) -> Bool {
        guard let number = number(at: end) else { return end == .right }
        return tile.has(number)
    }

    public func fits(_ tile: DominoTile) -> Bool { DominoEnd.allCases.contains { fits(tile, $0) } }

    mutating func place(_ tile: DominoTile, _ end: DominoEnd, seat: Int) {
        guard let left, let right else {
            placed = [Placed(tile: tile, left: tile.low, seat: seat)]
            return
        }
        switch end {
        case .left:
            placed.insert(Placed(tile: tile, left: tile.other(than: left), seat: seat), at: 0)
            firstIndex += 1
        case .right:
            placed.append(Placed(tile: tile, left: right, seat: seat))
        }
    }
}
