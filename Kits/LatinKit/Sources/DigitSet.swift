/// Um conjunto de números de 1 a 9.
public struct DigitSet: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }

    public init(_ digit: Int) { rawValue = 1 << UInt16(digit) }

    /// De 1 a `side`.
    public static func all(_ side: Int) -> DigitSet { DigitSet(rawValue: (1 << UInt16(side + 1)) - 2) }

    public var count: Int { rawValue.nonzeroBitCount }
    /// O único número, se há só um.
    public var single: Int? { count == 1 ? rawValue.trailingZeroBitCount : nil }
    public var digits: [Int] { (1...9).filter { contains(DigitSet($0)) } }
}
