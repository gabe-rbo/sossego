extension ChessPosition {
    // MARK: FEN

    /// Lê um FEN com quatro ou seis campos. Devolve `nil` para posições impossíveis de jogar.
    /// Direitos de roque sem rei e torre no lugar são ignorados, assim como en passant sem captura legal.
    public init?(fen: String) {
        let fields = fen.split(whereSeparator: \.isWhitespace)
        guard fields.count == 4 || fields.count == 6 else { return nil }

        let rows = fields[0].split(separator: "/", omittingEmptySubsequences: false)
        guard rows.count == 8 else { return nil }
        for (row, text) in rows.enumerated() {
            var file = 0
            for character in text {
                if let empty = character.wholeNumberValue, character.isASCII {
                    guard (1...8).contains(empty) else { return nil }
                    file += empty
                } else {
                    guard file < 8, let piece = ChessPiece(fenLetter: character) else { return nil }
                    toggle(piece.kind, piece.color, (7 - row) * 8 + file)
                    file += 1
                }
            }
            guard file == 8 else { return nil }
        }
        guard hasPlayableMaterial(.white), hasPlayableMaterial(.black),
              pawns & (Attacks.rank1 | Attacks.rank8) == 0 else { return nil }

        switch fields[1] {
        case "w": sideToMove = .white
        case "b": sideToMove = .black
        default: return nil
        }
        if sideToMove == .black { key ^= Zobrist.blackToMove }
        guard attackers(of: kingIndex(sideToMove.opposite), by: sideToMove, occupied: occupied) == 0 else { return nil }

        if fields[2] != "-" {
            for letter in fields[2] {
                guard let index = Array("KQkq").firstIndex(of: letter) else { return nil }
                let color: ChessColor = index < 2 ? .white : .black
                let base = color == .white ? 0 : 56
                let rook = Attacks.bit(base + (index % 2 == 0 ? 7 : 0))
                if kingIndex(color) == base + 4, rooks & pieces(of: color) & rook != 0 { castling |= 1 << UInt8(index) }
            }
            key ^= Zobrist.castling(castling)
        }

        if fields[3] != "-" {
            guard let square = ChessSquare(String(fields[3])) else { return nil }
            let index = square.index
            let pawnSquare = Attacks.bit(index ^ 8)
            // Atrás da casa de en passant fica a origem do peão, que tem de estar vazia.
            let forward = sideToMove == .white ? 8 : -8
            if square.rank == (sideToMove == .white ? 5 : 2),
               pawns & pieces(of: sideToMove.opposite) & pawnSquare != 0,
               occupied & (Attacks.bit(index) | Attacks.bit(index + forward)) == 0 {
                setEnPassantIfCapturable(index)
            }
        }

        if fields.count == 6 {
            guard let half = Int(fields[4]), let full = Int(fields[5]),
                  (0...10_000).contains(half), (0...100_000).contains(full) else { return nil }
            halfmoveClock = half
            fullmoveNumber = max(1, full)
        }
    }

    /// Um rei e no máximo as peças que oito promoções permitem. Também limita o número de lances legais.
    private func hasPlayableMaterial(_ color: ChessColor) -> Bool {
        let own = pieces(of: color)
        func count(_ set: Bitboard) -> Int { (set & own).nonzeroBitCount }
        let promoted = max(0, count(queens) - 1) + max(0, count(rooks) - 2)
            + max(0, count(bishops) - 2) + max(0, count(knights) - 2)
        return count(kings) == 1 && count(pawns) + promoted <= 8
    }

    public var fen: String {
        var text = ""
        for rank in (0..<8).reversed() {
            var empty = 0
            for file in 0..<8 {
                guard let piece = piece(at: ChessSquare(file: file, rank: rank)) else { empty += 1; continue }
                if empty > 0 { text += "\(empty)"; empty = 0 }
                text.append(piece.fenLetter)
            }
            if empty > 0 { text += "\(empty)" }
            if rank > 0 { text += "/" }
        }
        let rights = zip("KQkq", 0..<4).filter { castling >> UInt8($0.1) & 1 != 0 }.map(\.0)
        text += sideToMove == .white ? " w " : " b "
        text += rights.isEmpty ? "-" : String(rights)
        text += " \(enPassantSquare?.description ?? "-") \(halfmoveClock) \(fullmoveNumber)"
        return text
    }

    // MARK: Notação algébrica

    /// Notação algébrica brasileira do lance nesta posição, como "Cf3", "exd6", "e8=D+" ou "O-O".
    /// Devolve `nil` se o lance for ilegal.
    public func san(for move: ChessMove) -> String? {
        let legal = packedLegalMoves()
        guard legal.contains(PackedMove(move)), let next = applying(move) else { return nil }
        let kind = kind(at: move.from.index)

        var text: String
        if castlingRookMove(of: move) != nil {
            text = move.to.file == 6 ? "O-O" : "O-O-O"
        } else {
            let from = "\(move.from)"
            text = kind.letter
            let isCapture = captureSquare(of: move) != nil
            if kind == .pawn {
                if isCapture { text += from.prefix(1) }
            } else {
                let twins = legal
                    .filter { $0.to == move.to.index && $0.from != move.from.index && self.kind(at: $0.from) == kind }
                    .map { ChessSquare(index: $0.from) }
                if !twins.isEmpty {
                    if !twins.contains(where: { $0.file == move.from.file }) {
                        text += from.prefix(1)
                    } else if !twins.contains(where: { $0.rank == move.from.rank }) {
                        text += from.suffix(1)
                    } else {
                        text += from
                    }
                }
            }
            if isCapture { text += "x" }
            text += "\(move.to)"
            if let promotion = move.promotion { text += "=\(promotion.letter)" }
        }
        if next.isInCheck { text += next.hasLegalMove ? "+" : "#" }
        return text
    }
}

/// Salva a posição como FEN, o que valida tudo de novo ao abrir.
extension ChessPosition: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let position = ChessPosition(fen: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "FEN inválido")
        }
        self = position
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(fen)
    }
}
