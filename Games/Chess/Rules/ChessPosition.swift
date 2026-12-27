/// Uma posição de xadrez sem o histórico da partida: peças, vez, roques, en passant e contadores.
///
/// A casa de en passant só existe quando a captura é mesmo legal. Assim duas posições são iguais para
/// a regra da repetição exatamente quando têm a mesma `key`, e o FEN impresso traz "-" nos outros casos.
public struct ChessPosition: Hashable, Sendable {
    var white: Bitboard = 0
    var black: Bitboard = 0
    var pawns: Bitboard = 0
    var knights: Bitboard = 0
    var bishops: Bitboard = 0
    var rooks: Bitboard = 0
    var queens: Bitboard = 0
    var kings: Bitboard = 0

    /// Identidade da posição para a regra da repetição (Zobrist). Não inclui os contadores.
    public internal(set) var key: UInt64 = 0
    /// Bits: 1 e 2 para o roque pequeno e grande das brancas, 4 e 8 para os das pretas.
    var castling: UInt8 = 0
    /// Índice da casa de en passant, ou 64.
    var enPassant: UInt8 = 64
    public internal(set) var sideToMove: ChessColor = .white
    /// Meios-lances desde a última captura ou avanço de peão.
    public internal(set) var halfmoveClock: Int = 0
    /// Número do lance, a partir de 1. Aumenta depois da jogada das pretas.
    public internal(set) var fullmoveNumber: Int = 1

    public static let initial = ChessPosition(fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")!

    // MARK: Consultas

    public func piece(at square: ChessSquare) -> ChessPiece? {
        let bit = Attacks.bit(square.index)
        guard occupied & bit != 0 else { return nil }
        return ChessPiece(kind(at: square.index), white & bit != 0 ? .white : .black)
    }

    /// Todas as peças no tabuleiro, de a1 a h8.
    public var pieces: [(square: ChessSquare, piece: ChessPiece)] {
        SquareIterator(occupied).map { index in
            let square = ChessSquare(index: index)
            return (square, piece(at: square)!)
        }
    }

    public func kingSquare(of color: ChessColor) -> ChessSquare { ChessSquare(index: kingIndex(color)) }

    /// Verdadeiro se quem tem a vez está em xeque.
    public var isInCheck: Bool { checkers != 0 }

    /// Peças que dão xeque agora, para destacar no tabuleiro.
    public var checkingSquares: [ChessSquare] { SquareIterator(checkers).map(ChessSquare.init(index:)) }

    /// Destino de uma captura en passant legal, se houver.
    public var enPassantSquare: ChessSquare? { enPassant == 64 ? nil : ChessSquare(index: Int(enPassant)) }

    public func canCastle(_ color: ChessColor, kingside: Bool) -> Bool {
        castling & ((kingside ? 1 : 2) << (color == .white ? 0 : 2)) != 0
    }

    /// Material das brancas menos o das pretas, em peões (P1 C3 B3 T5 D9).
    public var materialBalance: Int {
        ChessPiece.Kind.allCases.reduce(0) { sum, kind in
            let set = bitboard(kind)
            return sum + kind.points * ((set & white).nonzeroBitCount - (set & black).nonzeroBitCount)
        }
    }

    /// Posição em que nenhuma sequência de lances leva ao mate por falta de peças: rei contra rei,
    /// um único cavalo ou bispo, ou só bispos, todos em casas da mesma cor.
    public var hasInsufficientMaterial: Bool {
        guard pawns | rooks | queens == 0 else { return false }
        if knights == 0 {
            return bishops & Attacks.lightSquares == 0 || bishops & ~Attacks.lightSquares == 0
        }
        return bishops == 0 && knights.nonzeroBitCount == 1
    }

    // MARK: Acesso interno

    @inline(__always) var occupied: Bitboard { white | black }
    @inline(__always) func pieces(of color: ChessColor) -> Bitboard { color == .white ? white : black }

    @inline(__always) func bitboard(_ kind: ChessPiece.Kind) -> Bitboard {
        switch kind {
        case .pawn: pawns
        case .knight: knights
        case .bishop: bishops
        case .rook: rooks
        case .queen: queens
        case .king: kings
        }
    }

    /// Só vale para casas ocupadas.
    @inline(__always) func kind(at square: Int) -> ChessPiece.Kind {
        let bit = Attacks.bit(square)
        if pawns & bit != 0 { return .pawn }
        if knights & bit != 0 { return .knight }
        if bishops & bit != 0 { return .bishop }
        if rooks & bit != 0 { return .rook }
        if queens & bit != 0 { return .queen }
        return .king
    }

    @inline(__always) func kingIndex(_ color: ChessColor) -> Int { (kings & pieces(of: color)).trailingZeroBitCount }

    /// Peças de `color` que atacam `square` com a ocupação dada.
    @inline(__always) func attackers(of square: Int, by color: ChessColor, occupied: Bitboard) -> Bitboard {
        let own = pieces(of: color)
        return own & (Attacks.pawns(Attacks.bit(square), color.opposite) & pawns
            | Attacks.knight(square) & knights
            | Attacks.king(square) & kings
            | Attacks.bishop(square, occupied) & (bishops | queens)
            | Attacks.rook(square, occupied) & (rooks | queens))
    }

    @inline(__always) var checkers: Bitboard {
        attackers(of: kingIndex(sideToMove), by: sideToMove.opposite, occupied: occupied)
    }

    /// Põe ou tira uma peça.
    @inline(__always) mutating func toggle(_ kind: ChessPiece.Kind, _ color: ChessColor, _ square: Int) {
        let bit = Attacks.bit(square)
        if color == .white { white ^= bit } else { black ^= bit }
        switch kind {
        case .pawn: pawns ^= bit
        case .knight: knights ^= bit
        case .bishop: bishops ^= bit
        case .rook: rooks ^= bit
        case .queen: queens ^= bit
        case .king: kings ^= bit
        }
        key ^= Zobrist.piece(kind, color, square)
    }

    // MARK: Fazer um lance

    /// Aplica um lance que já se sabe legal.
    @inline(__always) mutating func make(_ move: PackedMove) {
        let from = move.from, to = move.to
        let us = sideToMove, them = us.opposite
        let kind = kind(at: from)
        let oldEnPassant = Int(enPassant)

        key ^= Zobrist.enPassant(enPassant) ^ Zobrist.blackToMove
        enPassant = 64
        halfmoveClock &+= 1
        if us == .black { fullmoveNumber &+= 1 }

        if pieces(of: them) & Attacks.bit(to) != 0 {
            toggle(self.kind(at: to), them, to)
            halfmoveClock = 0
        }
        toggle(kind, us, from)
        toggle(move.promotion == 0 ? kind : ChessPiece.Kind(rawValue: move.promotion).unsafelyUnwrapped, us, to)

        if castling != 0 {
            var lost: UInt8 = 0
            if kind == .king { lost = us == .white ? 3 : 12 }
            lost |= Self.rightsLost(at: from) | Self.rightsLost(at: to)
            if castling & lost != 0 {
                key ^= Zobrist.castling(castling)
                castling &= ~lost
                key ^= Zobrist.castling(castling)
            }
            if kind == .king, abs(from - to) == 2 {
                toggle(.rook, us, to > from ? from + 3 : from - 4)
                toggle(.rook, us, (from + to) / 2)
            }
        }

        sideToMove = them
        if kind == .pawn {
            halfmoveClock = 0
            if to == oldEnPassant {
                toggle(.pawn, them, to ^ 8)
            } else if abs(from - to) == 16 {
                setEnPassantIfCapturable((from + to) / 2)
            }
        }
    }

    @inline(__always) private static func rightsLost(at square: Int) -> UInt8 {
        switch square {
        case 0: 2
        case 7: 1
        case 56: 8
        case 63: 4
        default: 0
        }
    }

    /// Registra a casa só se algum peão puder capturar ali sem deixar o próprio rei em xeque.
    mutating func setEnPassantIfCapturable(_ square: Int) {
        for from in SquareIterator(enPassantCapturers(square)) where isLegalEnPassant(from: from, to: square) {
            enPassant = UInt8(square)
            key ^= Zobrist.enPassant(enPassant)
            return
        }
    }

    @inline(__always) func enPassantCapturers(_ square: Int) -> Bitboard {
        Attacks.pawns(Attacks.bit(square), sideToMove.opposite) & pawns & pieces(of: sideToMove)
    }

    /// Refaz a ocupação sem os dois peões, o que cobre também a cravada horizontal.
    func isLegalEnPassant(from: Int, to: Int) -> Bool {
        let captured = Attacks.bit(to ^ 8)
        let after = (occupied ^ Attacks.bit(from) ^ captured) | Attacks.bit(to)
        return attackers(of: kingIndex(sideToMove), by: sideToMove.opposite, occupied: after) & ~captured == 0
    }

    // MARK: Lances legais

    static let maxMoves = 256

    /// Escreve os lances legais em `buffer` (ao menos `maxMoves` lugares) e devolve quantos são.
    /// Com `noisyOnly`, só capturas e promoções a dama.
    func generate(into buffer: UnsafeMutablePointer<PackedMove>, noisyOnly: Bool = false) -> Int {
        var count = 0
        let us = sideToMove, them = us.opposite
        let own = pieces(of: us), enemy = pieces(of: them), occupied = own | enemy
        let king = kingIndex(us)
        let checkers = attackers(of: king, by: them, occupied: occupied)
        let allowed = noisyOnly ? enemy : ~own

        @inline(__always) func add(_ from: Int, _ targets: Bitboard) {
            for to in SquareIterator(targets) {
                buffer[count] = PackedMove(from, to)
                count &+= 1
            }
        }

        let withoutKing = occupied ^ Attacks.bit(king)
        for to in SquareIterator(Attacks.king(king) & allowed)
        where attackers(of: to, by: them, occupied: withoutKing) == 0 {
            buffer[count] = PackedMove(king, to)
            count &+= 1
        }
        if checkers & (checkers &- 1) != 0 { return count }

        // Num xeque simples, as outras peças só podem capturar quem dá xeque ou interpor.
        var evasion = ~(0 as Bitboard)
        if checkers != 0 { evasion = checkers | Attacks.between(king, checkers.trailingZeroBitCount) }

        var pinned: Bitboard = 0
        let snipers = enemy & (Attacks.rook(king, 0) & (rooks | queens) | Attacks.bishop(king, 0) & (bishops | queens))
        for sniper in SquareIterator(snipers) {
            let blockers = Attacks.between(king, sniper) & occupied
            if blockers & (blockers &- 1) == 0 { pinned |= blockers & own }
        }
        @inline(__always) func mask(_ from: Int) -> Bitboard {
            pinned & Attacks.bit(from) == 0 ? evasion : evasion & Attacks.line(king, from)
        }

        for from in SquareIterator(knights & own & ~pinned) {
            add(from, Attacks.knight(from) & allowed & evasion)
        }
        for from in SquareIterator((bishops | queens) & own) {
            add(from, Attacks.bishop(from, occupied) & allowed & mask(from))
        }
        for from in SquareIterator((rooks | queens) & own) {
            add(from, Attacks.rook(from, occupied) & allowed & mask(from))
        }

        let forward = us == .white ? 8 : -8
        let startRank = us == .white ? 1 : 6
        let lastRanks = Attacks.rank1 | Attacks.rank8
        for from in SquareIterator(pawns & own) {
            var targets = Attacks.pawns(Attacks.bit(from), us) & enemy
            let one = Attacks.bit(from + forward) & ~occupied
            if one != 0 {
                targets |= noisyOnly ? one & lastRanks : one
                if !noisyOnly, from &>> 3 == startRank { targets |= Attacks.bit(from + 2 * forward) & ~occupied }
            }
            targets &= mask(from)
            if targets & lastRanks == 0 {
                add(from, targets)
            } else {
                for to in SquareIterator(targets) {
                    buffer[count] = PackedMove(from, to, promotion: 4)
                    count &+= 1
                    if noisyOnly { continue }
                    for kind: UInt8 in 1...3 {
                        buffer[count] = PackedMove(from, to, promotion: kind)
                        count &+= 1
                    }
                }
            }
        }
        if enPassant != 64 {
            let to = Int(enPassant)
            for from in SquareIterator(enPassantCapturers(to)) where isLegalEnPassant(from: from, to: to) {
                buffer[count] = PackedMove(from, to)
                count &+= 1
            }
        }

        if !noisyOnly, checkers == 0 {
            let rights = us == .white ? castling & 3 : castling &>> 2
            if rights & 1 != 0, occupied & (0b11 &<< Bitboard(king + 1)) == 0,
               attackers(of: king + 1, by: them, occupied: occupied) == 0,
               attackers(of: king + 2, by: them, occupied: occupied) == 0 {
                buffer[count] = PackedMove(king, king + 2)
                count &+= 1
            }
            if rights & 2 != 0, occupied & (0b111 &<< Bitboard(king - 3)) == 0,
               attackers(of: king - 1, by: them, occupied: occupied) == 0,
               attackers(of: king - 2, by: them, occupied: occupied) == 0 {
                buffer[count] = PackedMove(king, king - 2)
                count &+= 1
            }
        }
        return count
    }

    func packedLegalMoves() -> [PackedMove] {
        Array(unsafeUninitializedCapacity: Self.maxMoves) { buffer, count in
            count = generate(into: buffer.baseAddress!)
        }
    }

    var hasLegalMove: Bool {
        withUnsafeTemporaryAllocation(of: PackedMove.self, capacity: Self.maxMoves) {
            generate(into: $0.baseAddress!) > 0
        }
    }

    /// Todos os lances legais das peças, sem considerar os empates automáticos da partida.
    public func legalMoves() -> [ChessMove] { packedLegalMoves().map(\.publicMove) }

    public func legalMoves(from square: ChessSquare) -> [ChessMove] {
        packedLegalMoves().filter { $0.from == square.index }.map(\.publicMove)
    }

    public func isLegal(_ move: ChessMove) -> Bool { packed(move) != nil }

    /// Verdadeiro se ir de `from` a `to` é uma promoção legal e falta perguntar a peça.
    public func needsPromotion(from: ChessSquare, to: ChessSquare) -> Bool {
        isLegal(ChessMove(from: from, to: to, promotion: .queen))
    }

    /// Lance compacto, ou `nil` se for ilegal.
    func packed(_ move: ChessMove) -> PackedMove? {
        if let kind = move.promotion, kind == .pawn || kind == .king { return nil }
        let packed = PackedMove(move)
        return packedLegalMoves().contains(packed) ? packed : nil
    }

    /// A posição depois do lance, ou `nil` se ele for ilegal.
    public func applying(_ move: ChessMove) -> ChessPosition? {
        guard let packed = packed(move) else { return nil }
        var next = self
        next.make(packed)
        return next
    }

    /// A casa da peça capturada pelo lance: difere do destino no en passant. Supõe um lance legal.
    public func captureSquare(of move: ChessMove) -> ChessSquare? {
        if occupied & Attacks.bit(move.to.index) != 0 { return move.to }
        guard kind(at: move.from.index) == .pawn, move.from.file != move.to.file else { return nil }
        return ChessSquare(file: move.to.file, rank: move.from.rank)
    }

    /// O movimento da torre se o lance legal for um roque, para a animação.
    public func castlingRookMove(of move: ChessMove) -> (from: ChessSquare, to: ChessSquare)? {
        guard kings & Attacks.bit(move.from.index) != 0, abs(move.from.file - move.to.file) == 2 else { return nil }
        let rank = move.from.rank
        return move.to.file > move.from.file
            ? (ChessSquare(file: 7, rank: rank), ChessSquare(file: 5, rank: rank))
            : (ChessSquare(file: 0, rank: rank), ChessSquare(file: 3, rank: rank))
    }

    /// Conta as sequências de lances legais com `depth` meios-lances. Serve para conferir o gerador.
    public func perft(depth: Int) -> Int {
        guard depth > 0 else { return 1 }
        let buffer = UnsafeMutablePointer<PackedMove>.allocate(capacity: depth * Self.maxMoves)
        defer { buffer.deallocate() }
        return perft(depth, buffer)
    }

    private func perft(_ depth: Int, _ buffer: UnsafeMutablePointer<PackedMove>) -> Int {
        let count = generate(into: buffer)
        if depth == 1 { return count }
        var total = 0
        for index in 0..<count {
            var next = self
            next.make(buffer[index])
            total += next.perft(depth - 1, buffer + Self.maxMoves)
        }
        return total
    }
}
