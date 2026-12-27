import SuiteCore

/// Contagens de até quinze de cada mercadoria, em meio byte cada uma. O lugar 5 é o vale.
public struct Goods: Codable, Hashable, Sendable {
    /// Café, cacau, mel, mate e castanha.
    public static let kinds = 5
    /// O papel de fiado que vale por qualquer mercadoria.
    public static let voucher = 5

    var bits: UInt32 = 0

    public init() {}

    public init(_ counts: [Int]) {
        for (kind, count) in counts.enumerated() { self[kind] = count }
    }

    /// Uma de cada um destes tipos; repetir um tipo soma.
    public init(kinds: some Sequence<Int>) {
        for kind in kinds { self[kind] += 1 }
    }

    public subscript(_ kind: Int) -> Int {
        @inline(__always) get { Int(bits >> UInt32(kind * 4) & 15) }
        @inline(__always) set {
            let shift = UInt32(kind * 4)
            bits = bits & ~(15 << shift) | UInt32(truncatingIfNeeded: newValue & 15) << shift
        }
    }

    public var total: Int {
        var sum = 0, rest = bits
        while rest != 0 {
            sum += Int(rest & 15)
            rest >>= 4
        }
        return sum
    }

    public var isEmpty: Bool { bits == 0 }

    @inline(__always) static func + (a: Goods, b: Goods) -> Goods {
        var sum = a
        sum.bits += b.bits
        return sum
    }

    @inline(__always) static func - (a: Goods, b: Goods) -> Goods {
        var rest = a
        rest.bits -= b.bits
        return rest
    }

    /// Tem pelo menos isto de cada.
    func covers(_ other: Goods) -> Bool { (0...5).allSatisfy { self[$0] >= other[$0] } }
}

/// Um produto para pôr na prateleira: custa mercadorias uma vez e rende uma por turno para sempre.
public struct EmporioCard: Identifiable, Hashable, Sendable {
    public let id: Int
    /// 0 banca, 1 balcão, 2 vitrine.
    public let tier: Int
    /// A mercadoria que ele passa a render.
    public let good: Int
    public let fame: Int
    public let cost: Goods
    public let name: String

    public static let goodNames = ["Café", "Cacau", "Mel", "Mate", "Castanha"]
    public static let tierNames = ["Banca", "Balcão", "Vitrine"]

    /// Os custos de uma cor; as outras são a mesma tabela rodada. O primeiro número é da própria mercadoria.
    private static let table: [[(cost: [Int], fame: Int)]] = [
        [([0, 1, 1, 1, 1], 0), ([0, 2, 0, 1, 0], 0), ([0, 0, 3, 0, 1], 0), ([1, 0, 1, 2, 0], 0), ([0, 1, 0, 2, 2], 0),
         ([0, 0, 2, 0, 3], 1), ([0, 4, 0, 1, 0], 1)],
        [([0, 3, 2, 0, 2], 1), ([0, 1, 4, 2, 0], 2), ([0, 0, 0, 5, 1], 2), ([2, 0, 3, 3, 0], 2), ([3, 5, 0, 0, 0], 3)],
        [([0, 4, 3, 3, 4], 4), ([2, 0, 6, 0, 4], 4), ([0, 0, 0, 7, 1], 4), ([4, 7, 0, 0, 0], 5)],
    ]

    private static let names: [[String]] = [
        ["Coado", "Torra clara", "Pingado", "Café com canela", "Moído na hora", "Café gelado", "Bolo de café",
         "Torrefação", "Cafeteria", "Grão da serra", "Pão de café", "Clube do café",
         "Safra especial", "Café de exportação", "Armazém de grãos", "Casa do café"],
        ["Nibs", "Cacau em pó", "Bombom", "Brigadeiro", "Chocolate quente", "Barra ao leite", "Trufa",
         "Barra amarga", "Confeitaria", "Ovo de colher", "Licor de cacau", "Bolo de festa",
         "Cacau fino", "Chocolateria", "Coleção de trufas", "Casa do cacau"],
        ["Favo", "Mel silvestre", "Bala de mel", "Própolis", "Pão de mel", "Mel de laranjeira", "Hidromel",
         "Apiário", "Sabonete de mel", "Vela de cera", "Alfajor", "Cesta de café da manhã",
         "Mel raro", "Mel de abelha nativa", "Perfumaria", "Casa do mel"],
        ["Mate tostado", "Chimarrão", "Tereré", "Mate com limão", "Cuia", "Bomba", "Chá da tarde",
         "Ervateira", "Cuia entalhada", "Mate em lata", "Roda de mate", "Casa de chá",
         "Mate de sombra", "Mate envelhecido", "Prataria", "Casa do mate"],
        ["Castanha torrada", "Paçoca", "Farofa doce", "Granola", "Castanha caramelada", "Pé de moleque", "Leite de castanha",
         "Torrador", "Queijo de castanha", "Óleo prensado", "Nougat", "Bolo de castanha",
         "Castanha da floresta", "Cesta de Natal", "Empório de grãos", "Casa da castanha"],
    ]

    public static let all: [EmporioCard] = {
        var cards: [EmporioCard] = []
        var used = Array(repeating: 0, count: Goods.kinds)
        for tier in 0..<3 {
            for (cost, fame) in table[tier] {
                for good in 0..<Goods.kinds {
                    var goods = Goods()
                    for (offset, count) in cost.enumerated() { goods[(good + offset) % Goods.kinds] = count }
                    cards.append(EmporioCard(
                        id: cards.count, tier: tier, good: good, fame: fame, cost: goods, name: names[good][used[good]]))
                    used[good] += 1
                }
            }
        }
        return cards
    }()
}

/// Um freguês ilustre. Aparece sozinho para quem tem a prateleira que ele procura.
public struct EmporioGuest: Identifiable, Hashable, Sendable {
    public let id: Int
    /// Quantos produtos de cada mercadoria ele quer ver.
    public let wants: Goods
    public let name: String
    public static let fame = 3

    public static let all: [EmporioGuest] = {
        let names = ["A maestrina", "O botânico", "A confeiteira", "O capitão", "A poeta",
                     "O relojoeiro", "A florista", "O sanfoneiro", "A astrônoma", "O carteiro"]
        return names.enumerated().map { index, name in
            var wants = Goods()
            let first = index % 5
            if index < 5 {
                wants[first] = 4
                wants[(first + 2) % 5] = 3
            } else {
                wants[first] = 3
                wants[(first + 1) % 5] = 3
                wants[(first + 3) % 5] = 2
            }
            return EmporioGuest(id: index, wants: wants, name: name)
        }
    }()
}
