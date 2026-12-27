import SuiteCore

/// Cor das peças. As brancas ocupam o lugar 0 e as pretas o lugar 1.
public enum ChessColor: UInt8, CaseIterable, Codable, Hashable, Sendable {
    case white, black

    public var opposite: ChessColor { self == .white ? .black : .white }
    public var seat: Seat { Seat(Int(rawValue)) }
    public init?(seat: Seat) { self.init(rawValue: UInt8(truncatingIfNeeded: seat.index)) }

    /// "Brancas" ou "Pretas".
    public var name: String { self == .white ? "Brancas" : "Pretas" }
}

public struct ChessPiece: Hashable, Codable, Sendable {
    public enum Kind: UInt8, CaseIterable, Codable, Hashable, Sendable {
        case pawn, knight, bishop, rook, queen, king

        public var name: String {
            switch self {
            case .pawn: "peão"
            case .knight: "cavalo"
            case .bishop: "bispo"
            case .rook: "torre"
            case .queen: "dama"
            case .king: "rei"
            }
        }

        /// Letra da notação brasileira: R, D, T, B, C. Vazia para o peão.
        public var letter: String {
            switch self {
            case .pawn: ""
            case .knight: "C"
            case .bishop: "B"
            case .rook: "T"
            case .queen: "D"
            case .king: "R"
            }
        }

        /// Valor tradicional em peões. O rei vale zero.
        public var points: Int {
            switch self {
            case .pawn: 1
            case .knight, .bishop: 3
            case .rook: 5
            case .queen: 9
            case .king: 0
            }
        }
    }

    public let kind: Kind
    public let color: ChessColor

    public init(_ kind: Kind, _ color: ChessColor) {
        self.kind = kind
        self.color = color
    }

    var fenLetter: Character {
        let letter = Array("pnbrqk")[Int(kind.rawValue)]
        return color == .white ? Character(letter.uppercased()) : letter
    }

    init?(fenLetter: Character) {
        guard fenLetter.isASCII, let index = Array("pnbrqk").firstIndex(of: Character(fenLetter.lowercased())),
              let kind = Kind(rawValue: UInt8(index)) else { return nil }
        self.init(kind, fenLetter.isUppercase ? .white : .black)
    }
}

/// Uma das 64 casas. `file` vai de 0 (a) a 7 (h) e `rank` de 0 (1) a 7 (8).
public struct ChessSquare: Hashable, Sendable, CustomStringConvertible {
    /// `rank * 8 + file`: a1 é 0 e h8 é 63.
    public let index: Int

    public var file: Int { index & 7 }
    public var rank: Int { index >> 3 }
    /// A casa a1 é escura.
    public var isLight: Bool { (file + rank) & 1 == 1 }
    /// Nome algébrico, como "e4".
    public var description: String { "\(Array("abcdefgh")[file])\(rank + 1)" }

    public init(file: Int, rank: Int) {
        precondition((0..<8).contains(file) && (0..<8).contains(rank), "Casa fora do tabuleiro.")
        index = rank * 8 + file
    }

    public init?(_ name: String) {
        let bytes = Array(name.utf8)
        guard bytes.count == 2, (97...104).contains(bytes[0]), (49...56).contains(bytes[1]) else { return nil }
        self.init(index: Int(bytes[1] - 49) * 8 + Int(bytes[0] - 97))
    }

    init(index: Int) { self.index = index }

    /// As 64 casas, de a1 a h8.
    public static let all: [ChessSquare] = (0..<64).map(ChessSquare.init(index:))
}

extension ChessSquare: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let square = ChessSquare(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Casa inválida")
        }
        self = square
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// Um lance. O roque é o rei andando duas casas. `promotion` é obrigatório quando um peão chega à
/// última fileira e precisa ser `nil` em todos os outros casos.
public struct ChessMove: Hashable, Codable, Sendable, CustomStringConvertible {
    public let from: ChessSquare
    public let to: ChessSquare
    public let promotion: ChessPiece.Kind?

    public init(from: ChessSquare, to: ChessSquare, promotion: ChessPiece.Kind? = nil) {
        self.from = from
        self.to = to
        self.promotion = promotion
    }

    /// Coordenadas no formato UCI, como "e2e4" ou "e7e8q".
    public init?(_ text: String) {
        guard text.count == 4 || text.count == 5,
              let from = ChessSquare(String(text.prefix(2))),
              let to = ChessSquare(String(text.dropFirst(2).prefix(2))) else { return nil }
        var promotion: ChessPiece.Kind?
        if text.count == 5 {
            promotion = ChessPiece(fenLetter: text.last!)?.kind
            guard let kind = promotion, kind != .pawn, kind != .king else { return nil }
        }
        self.init(from: from, to: to, promotion: promotion)
    }

    public var description: String {
        "\(from)\(to)" + (promotion.map { String(ChessPiece($0, .black).fenLetter) } ?? "")
    }
}

/// Por que a partida acabou.
public enum ChessEnding: Hashable, Codable, Sendable {
    case checkmate(winner: ChessColor)
    case stalemate
    case repetition
    case fiftyMoves
    case insufficientMaterial

    public var winner: ChessColor? {
        if case .checkmate(let winner) = self { winner } else { nil }
    }

    /// Texto curto para a interface.
    public var explanation: String {
        switch self {
        case .checkmate: "Xeque-mate"
        case .stalemate: "Rei afogado"
        case .repetition: "Mesma posição pela terceira vez"
        case .fiftyMoves: "Cinquenta lances sem captura nem avanço de peão"
        case .insufficientMaterial: "Material insuficiente para dar mate"
        }
    }
}
