/// O que a terra dá.
public enum Good: Int, CaseIterable, Codable, Sendable {
    case wood, clay, corn, milk, stone

    public var name: String {
        switch self {
        case .wood: "madeira"
        case .clay: "barro"
        case .corn: "milho"
        case .milk: "leite"
        case .stone: "pedra"
        }
    }

    /// O terreno que dá este bem.
    public var land: String {
        switch self {
        case .wood: "Mata"
        case .clay: "Barreiro"
        case .corn: "Roça"
        case .milk: "Pasto"
        case .stone: "Pedreira"
        }
    }
}

/// As cartas compradas no baú.
public enum Card: Int, CaseIterable, Codable, Sendable {
    case sieve, feast, roadwork, plenty, broker

    public var name: String {
        switch self {
        case .sieve: "Peneira"
        case .feast: "Festa"
        case .roadwork: "Mutirão"
        case .plenty: "Fartura"
        case .broker: "Atravessador"
        }
    }

    public var note: String {
        switch self {
        case .sieve: "Leve o Saci para outro terreno e pegue um bem de um vizinho dali."
        case .feast: "Vale 1 ponto. Fica escondida até o fim."
        case .roadwork: "Abra duas estradas de graça."
        case .plenty: "Pegue dois bens quaisquer do armazém."
        case .broker: "Escolha um bem: todos entregam a você o que tiverem dele."
        }
    }

    /// Quantas há no baú.
    public var copies: Int {
        switch self {
        case .sieve: 14
        case .feast: 5
        case .roadwork, .plenty, .broker: 2
        }
    }
}

/// Quantos há de cada um de cinco tipos: a mão, um preço, o armazém ou as cartas de alguém.
public struct Count<Kind: RawRepresentable & CaseIterable & Sendable>: Hashable, Sendable where Kind.RawValue == Int {
    var values: SIMD8<Int8>

    init(values: SIMD8<Int8>) { self.values = values }
    public init() { values = .zero }

    public init(_ pairs: KeyValuePairs<Kind, Int>) {
        values = .zero
        for (kind, count) in pairs { self[kind] += count }
    }

    public static func each(_ count: Int) -> Self {
        var all = Self()
        for kind in Kind.allCases { all[kind] = count }
        return all
    }

    public subscript(kind: Kind) -> Int {
        get { Int(values[kind.rawValue]) }
        set { values[kind.rawValue] = Int8(truncatingIfNeeded: newValue) }
    }

    public var total: Int { Int(values.wrappedSum()) }
    public var isEmpty: Bool { values == .zero }
    var hasNegative: Bool { any(values .< 0) }
    public func contains(_ other: Self) -> Bool { all(values .>= other.values) }

    public static func + (a: Self, b: Self) -> Self { Self(values: a.values &+ b.values) }
    public static func - (a: Self, b: Self) -> Self { Self(values: a.values &- b.values) }
    public static func += (a: inout Self, b: Self) { a = a + b }
    public static func -= (a: inout Self, b: Self) { a = a - b }

    var floats: SIMD8<Float> { SIMD8<Float>(values) }
}

extension Count: Codable {
    public init(from decoder: any Decoder) throws {
        let list = try decoder.singleValueContainer().decode([Int8].self)
        guard list.count == 5 else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "São cinco tipos."))
        }
        values = .zero
        for (index, value) in list.enumerated() { values[index] = value }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode((0..<5).map { values[$0] })
    }
}

public typealias Goods = Count<Good>
public typealias Cards = Count<Card>

/// O que se paga por cada coisa.
public enum Price {
    public static let road: Goods = Goods([.wood: 1, .clay: 1])
    public static let ranch: Goods = Goods([.wood: 1, .clay: 1, .corn: 1, .milk: 1])
    public static let town: Goods = Goods([.corn: 2, .stone: 3])
    public static let card: Goods = Goods([.corn: 1, .milk: 1, .stone: 1])
}

/// Peças de cada um e do armazém.
public enum Supply {
    public static let roads = 15
    public static let ranches = 5
    public static let towns = 4
    public static let bank = 19
    /// Propostas de troca por vez.
    public static let offers = 5
    public static let longRoad = 5
    public static let manySieves = 3
}
