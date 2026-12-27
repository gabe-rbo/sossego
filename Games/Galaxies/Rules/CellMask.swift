import SuiteCore

/// Um conjunto de casas de um tabuleiro com até 15 linhas e 15 colunas, em 256 bits.
///
/// Cada linha tem uma coluna de sobra, sempre vazia, para que um passo de lado não caia na linha vizinha.
struct CellMask: Equatable, Sendable {
    private var a: UInt64 = 0, b: UInt64 = 0, c: UInt64 = 0, d: UInt64 = 0

    static let empty = CellMask()

    var isEmpty: Bool { a | b | c | d == 0 }
    var count: Int { a.nonzeroBitCount + b.nonzeroBitCount + c.nonzeroBitCount + d.nonzeroBitCount }

    func contains(_ bit: Int) -> Bool {
        let bit = UInt64(1) << UInt64(bit & 63) & (bit < 128 ? (bit < 64 ? a : b) : (bit < 192 ? c : d))
        return bit != 0
    }

    mutating func insert(_ bit: Int) {
        let mask = UInt64(1) << UInt64(bit & 63)
        switch bit >> 6 {
        case 0: a |= mask
        case 1: b |= mask
        case 2: c |= mask
        default: d |= mask
        }
    }

    var first: Int? {
        if a != 0 { return a.trailingZeroBitCount }
        if b != 0 { return 64 + b.trailingZeroBitCount }
        if c != 0 { return 128 + c.trailingZeroBitCount }
        return d == 0 ? nil : 192 + d.trailingZeroBitCount
    }

    func forEach(_ body: (Int) -> Void) {
        var rest = self
        while let bit = rest.first {
            body(bit)
            rest.removeFirst()
        }
    }

    private mutating func removeFirst() {
        if a != 0 { a &= a - 1 } else if b != 0 { b &= b - 1 } else if c != 0 { c &= c - 1 } else { d &= d - 1 }
    }

    static func | (x: Self, y: Self) -> Self { Self(a: x.a | y.a, b: x.b | y.b, c: x.c | y.c, d: x.d | y.d) }
    static func & (x: Self, y: Self) -> Self { Self(a: x.a & y.a, b: x.b & y.b, c: x.c & y.c, d: x.d & y.d) }
    /// As casas de `x` que não estão em `y`.
    static func - (x: Self, y: Self) -> Self { Self(a: x.a & ~y.a, b: x.b & ~y.b, c: x.c & ~y.c, d: x.d & ~y.d) }
    static func |= (x: inout Self, y: Self) { x = x | y }
    static func &= (x: inout Self, y: Self) { x = x & y }
    static func -= (x: inout Self, y: Self) { x = x - y }

    /// Anda `n` bits para frente, com `n` entre 1 e 63.
    private func advanced(_ n: UInt64) -> Self {
        Self(a: a << n, b: b << n | a >> (64 - n), c: c << n | b >> (64 - n), d: d << n | c >> (64 - n))
    }

    private func retreated(_ n: UInt64) -> Self {
        Self(a: a >> n | b << (64 - n), b: b >> n | c << (64 - n), c: c >> n | d << (64 - n), d: d >> n)
    }

    /// As casas que tocam estas por um lado, e estas.
    func grown(stride: Int) -> Self {
        let row = UInt64(stride)
        return self | advanced(1) | retreated(1) | advanced(row) | retreated(row)
    }

    /// Tudo o que se alcança a partir daqui sem sair de `area`.
    func flooded(in area: Self, stride: Int) -> Self {
        var reached = self
        while true {
            let next = reached.grown(stride: stride) & area | self
            if next == reached { return reached }
            reached = next
        }
    }
}
