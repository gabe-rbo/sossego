import CardCore

/// Quanto vale a melhor combinação de cinco cartas em um conjunto de cinco a sete.
///
/// Cada valor (do 2, bit 0, ao ás, bit 12) é um bit. O resultado se compara como um número: primeiro a combinação, depois
/// as cartas dela, depois as que desempatam.
public struct HandRank: Comparable, Hashable, Codable, Sendable {
    public enum Category: Int, CaseIterable, Sendable {
        case highCard, pair, twoPairs, threeOfAKind, straight, flush, fullHouse, fourOfAKind, straightFlush
    }

    let score: Int

    public var category: Category { Category(rawValue: score >> 39)! }
    /// Os valores que formam a combinação, do maior para o menor. Nas sequências, só a carta mais alta.
    public var ranks: [Rank] { Self.ranks(score >> 26 & 0x1FFF) + Self.ranks(score >> 13 & 0x1FFF) }
    /// Os valores que desempatam.
    public var kickers: [Rank] { Self.ranks(score & 0x1FFF) }
    public var isRoyal: Bool { category == .straightFlush && ranks == [.ace] }

    public static func < (a: HandRank, b: HandRank) -> Bool { a.score < b.score }

    private static func ranks(_ mask: Int) -> [Rank] {
        (0..<13).reversed().filter { mask >> $0 & 1 == 1 }.map { $0 == 12 ? .ace : Rank(rawValue: $0 + 2)! }
    }

    private init(_ category: Category, _ main: Int = 0, _ second: Int = 0, _ rest: Int = 0) {
        score = category.rawValue << 39 | main << 26 | second << 13 | rest
    }

    public init(_ cards: some Sequence<Card>) { self.init(mask: cards.reduce(0) { $0 | $1.bit }) }

    /// Uma carta por bit: 13 bits por naipe, a cada 16.
    init(mask: UInt64) {
        let a = Int(mask & 0x1FFF), b = Int(mask >> 16 & 0x1FFF), c = Int(mask >> 32 & 0x1FFF), d = Int(mask >> 48 & 0x1FFF)
        let any = a | b | c | d
        let suited = a.nonzeroBitCount >= 5 ? a : b.nonzeroBitCount >= 5 ? b : c.nonzeroBitCount >= 5 ? c
            : d.nonzeroBitCount >= 5 ? d : 0
        if suited != 0 {
            let straight = Self.straight(suited)
            // Com sete cartas não cabem um flush e uma quadra ou um full house.
            self = straight > 0 ? HandRank(.straightFlush, straight) : HandRank(.flush, 0, 0, Self.top(suited, 5))
            return
        }
        let pairs = a & b | c & d | (a | b) & (c | d), trips = a & b & (c | d) | c & d & (a | b), quads = a & b & c & d
        if quads != 0 {
            self = HandRank(.fourOfAKind, quads, 0, Self.top(any & ~quads, 1))
            return
        }
        if trips != 0 {
            let three = Self.top(trips, 1), rest = pairs & ~three
            if rest != 0 {
                self = HandRank(.fullHouse, three, Self.top(rest, 1))
                return
            }
        }
        let straight = Self.straight(any)
        if straight > 0 { self = HandRank(.straight, straight) }
        else if trips != 0 { self = HandRank(.threeOfAKind, trips, 0, Self.top(any & ~trips, 2)) }
        else if pairs.nonzeroBitCount >= 2 {
            let two = Self.top(pairs, 2)
            self = HandRank(.twoPairs, two, 0, Self.top(any & ~two, 1))
        } else if pairs != 0 { self = HandRank(.pair, pairs, 0, Self.top(any & ~pairs, 3)) }
        else { self = HandRank(.highCard, 0, 0, Self.top(any, 5)) }
    }

    /// O bit da carta mais alta de uma sequência, ou zero. O ás também vale antes do 2.
    @inline(__always) private static func straight(_ mask: Int) -> Int {
        let low = mask << 1 | mask >> 12
        let runs = low & low << 1 & low << 2 & low << 3 & low << 4
        return runs == 0 ? 0 : 1 << (Int.bitWidth - 2 - runs.leadingZeroBitCount)
    }

    /// Os `count` bits mais altos.
    @inline(__always) private static func top(_ mask: Int, _ count: Int) -> Int {
        var mask = mask
        while mask.nonzeroBitCount > count { mask &= mask - 1 }
        return mask
    }
}

extension Card {
    /// Do 2, zero, ao ás, 12.
    var height: Int { (rank!.rawValue + 11) % 13 }
    var bit: UInt64 { 1 << UInt64(suit!.rawValue * 16 + height) }
}
