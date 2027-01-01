/// A mancha que o papel ocupa na mesa, sem contar camadas.
///
/// A mesa tem até 8 × 8 casas, e as duas diagonais cortam cada casa em quatro triângulos. As dobras permitidas seguem só
/// as linhas desse desenho, e o reflexo de um triângulo em qualquer uma delas é outro triângulo. Por isso a conta é exata:
/// nada é arredondado, e duas manchas são iguais quando os bits são iguais.
public struct Silhouette: Hashable, Sendable {
    /// Os triângulos de cima, da direita, de baixo e da esquerda de cada casa. O bit é `linha * 8 + coluna`.
    var top: UInt64, right: UInt64, bottom: UInt64, left: UInt64

    static let empty = Silhouette(top: 0, right: 0, bottom: 0, left: 0)

    init(top: UInt64, right: UInt64, bottom: UInt64, left: UInt64) {
        (self.top, self.right, self.bottom, self.left) = (top, right, bottom, left)
    }

    /// Casas inteiras.
    init(cells: UInt64) { self.init(top: cells, right: cells, bottom: cells, left: cells) }

    /// Um quadrado de casas inteiras, com o canto de cima à esquerda em (`origin`, `origin`).
    init(square side: Int, at origin: Int) {
        var cells: UInt64 = 0
        for row in origin..<origin + side { for column in origin..<origin + side { cells |= 1 << UInt64(row * 8 + column) } }
        self.init(cells: cells)
    }

    /// Em triângulos: quatro por casa.
    public var area: Int { top.nonzeroBitCount + right.nonzeroBitCount + bottom.nonzeroBitCount + left.nonzeroBitCount }
    public var isEmpty: Bool { top | right | bottom | left == 0 }

    public static func & (a: Self, b: Self) -> Self {
        Self(top: a.top & b.top, right: a.right & b.right, bottom: a.bottom & b.bottom, left: a.left & b.left)
    }

    public static func | (a: Self, b: Self) -> Self {
        Self(top: a.top | b.top, right: a.right | b.right, bottom: a.bottom | b.bottom, left: a.left | b.left)
    }

    public func subtracting(_ other: Self) -> Self {
        Self(top: top & ~other.top, right: right & ~other.right, bottom: bottom & ~other.bottom, left: left & ~other.left)
    }

    public func isSubset(of other: Self) -> Bool { subtracting(other).isEmpty }

    // MARK: Triângulos, um a um

    /// Os quatro pedaços de uma casa.
    public enum Part: Int, CaseIterable, Sendable { case top, right, bottom, left }

    public func contains(_ part: Part, row: Int, column: Int) -> Bool {
        guard (0..<8).contains(row), (0..<8).contains(column) else { return false }
        return self[part] >> UInt64(row * 8 + column) & 1 == 1
    }

    subscript(part: Part) -> UInt64 {
        get {
            switch part {
            case .top: top
            case .right: right
            case .bottom: bottom
            case .left: left
            }
        }
        set {
            switch part {
            case .top: top = newValue
            case .right: right = newValue
            case .bottom: bottom = newValue
            case .left: left = newValue
            }
        }
    }

    // MARK: Reflexos

    /// O reflexo em uma linha. O que cairia fora das 8 × 8 casas some: quem chama confere a área.
    func reflected(in crease: Crease) -> Silhouette {
        let c = crease.offset
        switch crease.axis {
        case .vertical:
            func move(_ bits: UInt64) -> UInt64 { Self.shifted(Self.flippedColumns(bits), rows: 0, columns: 2 * c - 8) }
            return Silhouette(top: move(top), right: move(left), bottom: move(bottom), left: move(right))
        case .horizontal:
            func move(_ bits: UInt64) -> UInt64 { Self.shifted(bits.byteSwapped, rows: 2 * c - 8, columns: 0) }
            return Silhouette(top: move(bottom), right: move(right), bottom: move(top), left: move(left))
        case .falling:
            func move(_ bits: UInt64) -> UInt64 { Self.shifted(Self.transposed(bits), rows: -c, columns: c) }
            return Silhouette(top: move(left), right: move(bottom), bottom: move(right), left: move(top))
        case .rising:
            func move(_ bits: UInt64) -> UInt64 {
                Self.shifted(Self.flippedColumns(Self.transposed(bits)).byteSwapped, rows: c - 8, columns: c - 8)
            }
            return Silhouette(top: move(right), right: move(top), bottom: move(left), left: move(bottom))
        }
    }

    private static func flippedColumns(_ bits: UInt64) -> UInt64 {
        var x = bits
        x = (x >> 1) & 0x5555_5555_5555_5555 | (x & 0x5555_5555_5555_5555) << 1
        x = (x >> 2) & 0x3333_3333_3333_3333 | (x & 0x3333_3333_3333_3333) << 2
        return (x >> 4) & 0x0F0F_0F0F_0F0F_0F0F | (x & 0x0F0F_0F0F_0F0F_0F0F) << 4
    }

    /// Troca linhas por colunas.
    private static func transposed(_ bits: UInt64) -> UInt64 {
        var x = bits
        var t = (x ^ (x >> 7)) & 0x00AA_00AA_00AA_00AA
        x ^= t ^ (t << 7)
        t = (x ^ (x >> 14)) & 0x0000_CCCC_0000_CCCC
        x ^= t ^ (t << 14)
        t = (x ^ (x >> 28)) & 0x0000_0000_F0F0_F0F0
        return x ^ t ^ (t << 28)
    }

    private static func shifted(_ bits: UInt64, rows: Int, columns: Int) -> UInt64 {
        guard abs(rows) < 8, abs(columns) < 8 else { return 0 }
        // As colunas que não saem do lado.
        let row: UInt64 = columns >= 0 ? 0xFF >> UInt64(columns) : 0xFF << UInt64(-columns) & 0xFF
        let kept = bits & (row &* 0x0101_0101_0101_0101)
        // Deslocamento com sinal: negativo anda para o outro lado.
        let moved = columns >= 0 ? kept << UInt64(columns) : kept >> UInt64(-columns)
        return rows >= 0 ? moved << UInt64(rows * 8) : moved >> UInt64(-rows * 8)
    }
}
