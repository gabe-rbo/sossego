/// Conjunto de casas: o bit `i` é a casa de índice `i`.
typealias Bitboard = UInt64

/// Lance compacto: origem nos bits 0–5, destino nos bits 6–11, promoção nos bits 12–14 (0 = nenhuma).
struct PackedMove: Equatable {
    var raw: UInt16

    static let none = PackedMove(raw: 0)

    @inline(__always) init(raw: UInt16) { self.raw = raw }
    @inline(__always) init(_ from: Int, _ to: Int, promotion: UInt8 = 0) {
        raw = UInt16(truncatingIfNeeded: from | to &<< 6 | Int(promotion) &<< 12)
    }

    @inline(__always) var from: Int { Int(raw & 63) }
    @inline(__always) var to: Int { Int(raw &>> 6 & 63) }
    /// O mesmo valor de `ChessPiece.Kind.rawValue`, ou 0.
    @inline(__always) var promotion: UInt8 { UInt8(truncatingIfNeeded: raw &>> 12) }

    init(_ move: ChessMove) {
        self.init(move.from.index, move.to.index, promotion: move.promotion?.rawValue ?? 0)
    }

    var publicMove: ChessMove {
        ChessMove(from: ChessSquare(index: from), to: ChessSquare(index: to),
                  promotion: promotion == 0 ? nil : ChessPiece.Kind(rawValue: promotion))
    }
}

/// Ataques calculados por aritmética, sem tabelas: nada para inicializar nem para guardar em memória.
enum Attacks {
    static let fileA: Bitboard = 0x0101_0101_0101_0101
    static let fileH: Bitboard = 0x8080_8080_8080_8080
    static let rank1: Bitboard = 0xFF
    static let rank8: Bitboard = 0xFF00_0000_0000_0000
    static let lightSquares: Bitboard = 0x55AA_55AA_55AA_55AA

    @inline(__always) static func bit(_ square: Int) -> Bitboard { 1 &<< Bitboard(truncatingIfNeeded: square) }

    @inline(__always) static func king(_ square: Int) -> Bitboard {
        let b = bit(square)
        let row = b | (b & ~fileA) &>> 1 | (b & ~fileH) &<< 1
        return (row | row &<< 8 | row &>> 8) ^ b
    }

    @inline(__always) static func knight(_ square: Int) -> Bitboard {
        let b = bit(square)
        let one = (b & ~fileA) &>> 1 | (b & ~fileH) &<< 1
        let two = (b & 0xFCFC_FCFC_FCFC_FCFC) &>> 2 | (b & 0x3F3F_3F3F_3F3F_3F3F) &<< 2
        return one &<< 16 | one &>> 16 | two &<< 8 | two &>> 8
    }

    /// Casas atacadas por todos os peões de `pawns`.
    @inline(__always) static func pawns(_ pawns: Bitboard, _ color: ChessColor) -> Bitboard {
        color == .white
            ? (pawns & ~fileA) &<< 7 | (pawns & ~fileH) &<< 9
            : (pawns & ~fileA) &>> 9 | (pawns & ~fileH) &>> 7
    }

    @inline(__always) static func file(_ s: Int) -> Bitboard { fileA &<< Bitboard(truncatingIfNeeded: s & 7) }
    @inline(__always) static func rank(_ s: Int) -> Bitboard { rank1 &<< Bitboard(truncatingIfNeeded: s & 56) }
    @inline(__always) static func diagonal(_ s: Int) -> Bitboard {
        let d = (s & 7) - (s &>> 3)
        let main: Bitboard = 0x8040_2010_0804_0201
        return d >= 0 ? main &>> Bitboard(truncatingIfNeeded: d &* 8) : main &<< Bitboard(truncatingIfNeeded: -d &* 8)
    }
    @inline(__always) static func antidiagonal(_ s: Int) -> Bitboard {
        let d = 7 - (s & 7) - (s &>> 3)
        let main: Bitboard = 0x0102_0408_1020_4080
        return d >= 0 ? main &>> Bitboard(truncatingIfNeeded: d &* 8) : main &<< Bitboard(truncatingIfNeeded: -d &* 8)
    }

    /// Alcance numa linha nos dois sentidos, até o primeiro bloqueio inclusive ("obstruction difference").
    @inline(__always) private static func slide(_ s: Int, _ line: Bitboard, _ occupied: Bitboard) -> Bitboard {
        let b = bit(s)
        let below = line & (b &- 1)
        let above = line & ~(b | (b &- 1))
        let nearestBelow = (1 as Bitboard) &<< Bitboard(truncatingIfNeeded: 63 - ((occupied & below) | 1).leadingZeroBitCount)
        let blockersAbove = occupied & above
        return (below | above) & (blockersAbove ^ (blockersAbove &- nearestBelow))
    }

    @inline(__always) static func bishop(_ s: Int, _ occupied: Bitboard) -> Bitboard {
        slide(s, diagonal(s), occupied) | slide(s, antidiagonal(s), occupied)
    }
    @inline(__always) static func rook(_ s: Int, _ occupied: Bitboard) -> Bitboard {
        slide(s, file(s), occupied) | slide(s, rank(s), occupied)
    }

    /// A linha reta que passa pelas duas casas, ou vazio se não estiverem alinhadas.
    @inline(__always) static func line(_ a: Int, _ b: Int) -> Bitboard {
        let target = bit(b)
        if rank(a) & target != 0 { return rank(a) }
        if file(a) & target != 0 { return file(a) }
        if diagonal(a) & target != 0 { return diagonal(a) }
        return antidiagonal(a) & target != 0 ? antidiagonal(a) : 0
    }

    /// As casas estritamente entre duas casas alinhadas.
    @inline(__always) static func between(_ a: Int, _ b: Int) -> Bitboard {
        let low = min(a, b), high = max(a, b)
        return line(a, b) & (bit(high) &- 1) & ~(bit(low) | (bit(low) &- 1))
    }
}

/// Percorre os índices das casas de um conjunto.
struct SquareIterator: Sequence, IteratorProtocol {
    var remaining: Bitboard
    @inline(__always) init(_ squares: Bitboard) { remaining = squares }
    @inline(__always) mutating func next() -> Int? {
        guard remaining != 0 else { return nil }
        let square = remaining.trailingZeroBitCount
        remaining &= remaining &- 1
        return square
    }
}

/// Chaves de Zobrist derivadas do índice por SplitMix64: fixas para sempre e sem tabela.
enum Zobrist {
    @inline(__always) static func key(_ index: Int) -> UInt64 {
        var z = UInt64(truncatingIfNeeded: index &+ 1) &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z &>> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z &>> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z &>> 31)
    }
    @inline(__always) static func piece(_ kind: ChessPiece.Kind, _ color: ChessColor, _ square: Int) -> UInt64 {
        key((Int(color.rawValue) &* 6 &+ Int(kind.rawValue)) &* 64 &+ square)
    }
    @inline(__always) static func castling(_ rights: UInt8) -> UInt64 { rights == 0 ? 0 : key(768 &+ Int(rights)) }
    @inline(__always) static func enPassant(_ square: UInt8) -> UInt64 { square == 64 ? 0 : key(784 &+ Int(square & 7)) }
    static let blackToMove: UInt64 = 0x5D1C_9E8B_A7F3_6421
}
