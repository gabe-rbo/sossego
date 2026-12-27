import SuiteCore

/// Quem joga para cima começa, menos nas partidas com vantagem. Em japonês, *sente* e *gote*.
public enum ShogiColor: Int, CaseIterable, Codable, Hashable, Sendable {
    case black, white

    @inlinable public var opposite: ShogiColor { self == .black ? .white : .black }
    public var seat: Seat { Seat(rawValue) }
}

public enum ShogiKind: Int, CaseIterable, Codable, Hashable, Sendable {
    case pawn, lance, knight, silver, gold, bishop, rook, king
    case tokin, promotedLance, promotedKnight, promotedSilver
    /// O bispo promovido, ou cavalo-dragão, e a torre promovida, ou dragão.
    case horse = 13, dragon

    /// As que podem ficar na mão, da menor para a maior.
    public static let droppable: [ShogiKind] = [.pawn, .lance, .knight, .silver, .gold, .bishop, .rook]

    public var isPromoted: Bool { rawValue >= 8 }
    public var promoted: ShogiKind? { self == .gold || self == .king || isPromoted ? nil : ShogiKind(rawValue: rawValue + 8) }
    /// Como a peça volta para a mão de quem a captura.
    public var base: ShogiKind { ShogiKind(rawValue: rawValue & 7)! }

    var letter: Character { Array("PLNSGBRK")[rawValue & 7] }
    init?(letter: Character) {
        guard let index = "PLNSGBRK".firstIndex(of: letter) else { return nil }
        self.init(rawValue: "PLNSGBRK".distance(from: "PLNSGBRK".startIndex, to: index))
    }
}

public struct ShogiPiece: Hashable, Sendable {
    public let kind: ShogiKind
    public let color: ShogiColor

    public init(_ kind: ShogiKind, _ color: ShogiColor) { (self.kind, self.color) = (kind, color) }

    var code: UInt8 { UInt8(kind.rawValue | color.rawValue << 4) }
    init?(code: UInt8) {
        guard code != ShogiPosition.empty else { return nil }
        self.init(ShogiKind(rawValue: Int(code) & 15)!, ShogiColor(rawValue: Int(code) >> 4)!)
    }
}

/// Uma casa, de 0 a 80, por linhas a partir do alto à esquerda, vista por quem joga para cima.
public struct ShogiSquare: Hashable, Sendable {
    public let index: Int

    public init(index: Int) { self.index = index }
    public init(row: Int, column: Int) { index = row * 9 + column }

    public var row: Int { index / 9 }
    public var column: Int { index % 9 }
    public static let all = (0..<81).map(ShogiSquare.init(index:))

    /// A coluna se conta da direita, com algarismo, e a linha de cima, com letra: "7g".
    public var name: String { "\(9 - column)\(Array("abcdefghi")[row])" }

    init?(name: Substring) {
        guard name.count == 2, let file = name.first?.wholeNumberValue, (1...9).contains(file),
              let row = Array("abcdefghi").firstIndex(of: name.last!) else { return nil }
        self.init(row: row, column: 9 - file)
    }
}

/// Mover uma peça do tabuleiro ou pôr uma da mão. Gravado como na notação dos programas: "7g7f", "8h2b+", "P*5e".
public struct ShogiMove: Hashable, Sendable, Codable, CustomStringConvertible {
    /// De 0 a 80, a casa de saída; de 81 a 87, a peça da mão.
    let source: UInt8
    let target: UInt8
    public let promotes: Bool

    @inline(__always) init(source: Int, target: Int, promotes: Bool = false) {
        (self.source, self.target, self.promotes) = (UInt8(truncatingIfNeeded: source), UInt8(truncatingIfNeeded: target), promotes)
    }

    public init(from: ShogiSquare, to: ShogiSquare, promotes: Bool = false) {
        self.init(source: from.index, target: to.index, promotes: promotes)
    }

    public init(drop kind: ShogiKind, to: ShogiSquare) { self.init(source: 81 + kind.base.rawValue, target: to.index) }

    @inline(__always) var isDrop: Bool { source >= 81 }
    public var from: ShogiSquare? { isDrop ? nil : ShogiSquare(index: Int(source)) }
    public var to: ShogiSquare { ShogiSquare(index: Int(target)) }
    public var drop: ShogiKind? { isDrop ? ShogiKind(rawValue: Int(source) - 81) : nil }

    public var description: String {
        (drop.map { "\($0.letter)*" } ?? from!.name) + to.name + (promotes ? "+" : "")
    }

    public init?(_ text: String) {
        let isPromotion = text.last == "+", text = isPromotion ? text.dropLast() : text[...]
        guard text.count == 4, let to = ShogiSquare(name: text.suffix(2)) else { return nil }
        if text.dropFirst().first == "*" {
            guard !isPromotion, let kind = ShogiKind(letter: text.first!), kind != .king else { return nil }
            self.init(drop: kind, to: to)
        } else {
            guard let from = ShogiSquare(name: text.prefix(2)) else { return nil }
            self.init(from: from, to: to, promotes: isPromotion)
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let move = ShogiMove(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Lance ilegível")
        }
        self = move
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
