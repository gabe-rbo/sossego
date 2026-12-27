/// Avaliação estática: material, colocação, mobilidade, peões e segurança do rei, com uma nota para o
/// meio-jogo e outra para o final, misturadas conforme as peças que restam.
///
/// Os valores de colocação saem de fórmulas simples de centralização e avanço, próprias deste jogo.
struct Evaluator: ~Copyable {
    /// Par (meio-jogo, final), em centipeões.
    typealias Score = SIMD2<Int32>

    /// Peça * 64 + casa, do ponto de vista das brancas.
    private let placement: UnsafeMutablePointer<Score>

    init() {
        placement = .allocate(capacity: 6 * 64)
        for kind in ChessPiece.Kind.allCases {
            for square in 0..<64 {
                placement[Int(kind.rawValue) * 64 + square] = Self.placement(kind, file: square & 7, rank: square >> 3)
            }
        }
    }

    deinit { placement.deallocate() }

    private static func placement(_ kind: ChessPiece.Kind, file: Int, rank: Int) -> Score {
        let fileCenter = min(file, 7 - file), rankCenter = min(rank, 7 - rank)
        let center = fileCenter + rankCenter
        var middle: Int, end: Int
        switch kind {
        case .pawn:
            guard (1...6).contains(rank) else { return .zero }
            middle = 85 + [0, 0, 2, 8, 16, 30, 50][rank]
            end = 105 + 6 * (rank - 1)
            if fileCenter == 3 { middle += [0, -14, 8, 20, 22, 10, 0][rank] }
            if fileCenter == 2 { middle += [0, -2, 2, 8, 8, 4, 0][rank] }
        case .knight:
            middle = 285 + 10 * center + (rank == 0 ? -8 : 0) + ((3...5).contains(rank) && fileCenter >= 2 ? 8 : 0)
            end = 272 + 8 * center
        case .bishop:
            middle = 318 + 5 * center + (rank == 0 ? -10 : 0) + (file == rank || file + rank == 7 ? 6 : 0)
            end = 312 + 4 * center
        case .rook:
            middle = 480 + 3 * fileCenter + (rank == 6 ? 18 : 0)
            end = 530 + (rank == 6 ? 12 : 0)
        case .queen:
            middle = 955 + 2 * center
            end = 960 + 6 * center
        case .king:
            middle = rank == 0 ? [15, 24, 20, -8, 0, -6, 30, 18][file] : -10 - 15 * rank
            end = 12 * center - 36
        }
        return Score(Int32(middle), Int32(end))
    }

    private static func passedBonus(_ rank: Int) -> Int32 {
        switch rank {
        case 3: 18
        case 4: 38
        case 5: 70
        case 6: 115
        default: 8
        }
    }

    /// Nota em centipeões do ponto de vista de quem tem a vez.
    func evaluate(_ p: ChessPosition) -> Int {
        var score = side(p, .white) &- side(p, .black)
        mopUp(p, &score)

        let phase = min(24, (p.knights | p.bishops).nonzeroBitCount + 2 * p.rooks.nonzeroBitCount
            + 4 * p.queens.nonzeroBitCount)
        var total = (Int(score.x) * phase + Int(score.y) * (24 - phase)) / 24
        total = scaled(total, p)
        return (p.sideToMove == .white ? total : -total) + 10
    }

    @inline(__always) private func side(_ p: ChessPosition, _ us: ChessColor) -> Score {
        let own = p.pieces(of: us), enemy = p.pieces(of: us.opposite), occupied = own | enemy
        let flip = us == .white ? 0 : 56
        let ownPawns = p.pawns & own, enemyPawns = p.pawns & enemy
        let available = ~(own | Attacks.pawns(enemyPawns, us.opposite))
        let enemyKing = p.kingIndex(us.opposite), ownKing = p.kingIndex(us)
        let kingZone = Attacks.king(enemyKing) | Attacks.bit(enemyKing)
        var pressure: Int32 = 0
        var total = Score.zero

        @inline(__always) func place(_ kind: ChessPiece.Kind, _ square: Int) {
            total &+= placement[Int(kind.rawValue) &* 64 &+ (square ^ flip)]
        }
        @inline(__always) func activity(_ attacks: Bitboard, _ average: Int32, _ weight: Score, _ danger: Int32) {
            let moves = Int32((attacks & available).nonzeroBitCount) &- average
            total &+= weight &* Score(repeating: moves)
            pressure &+= danger &* Int32((attacks & kingZone).nonzeroBitCount)
        }

        for s in SquareIterator(p.knights & own) {
            place(.knight, s)
            activity(Attacks.knight(s), 4, Score(4, 4), 2)
        }
        for s in SquareIterator(p.bishops & own) {
            place(.bishop, s)
            activity(Attacks.bishop(s, occupied), 6, Score(5, 5), 2)
        }
        for s in SquareIterator(p.rooks & own) {
            place(.rook, s)
            activity(Attacks.rook(s, occupied), 6, Score(2, 4), 3)
            let file = Attacks.file(s)
            if file & ownPawns == 0 { total &+= file & enemyPawns == 0 ? Score(24, 10) : Score(12, 6) }
        }
        for s in SquareIterator(p.queens & own) {
            place(.queen, s)
            activity(Attacks.rook(s, occupied) | Attacks.bishop(s, occupied), 13, Score(1, 2), 5)
        }
        if (p.bishops & own).nonzeroBitCount >= 2 { total &+= Score(28, 45) }
        total.x &+= min(pressure &* pressure / 8, 260)

        for s in SquareIterator(ownPawns) {
            place(.pawn, s)
            let file = Attacks.file(s)
            let neighbors = (file & ~Attacks.fileA) &>> 1 | (file & ~Attacks.fileH) &<< 1
            let row = s &>> 3
            let ahead = us == .white
                ? (row == 7 ? 0 : ~(0 as Bitboard) &<< Bitboard(8 * (row + 1)))
                : (Attacks.bit(row * 8) &- 1)
            if neighbors & ownPawns == 0 { total &-= Score(11, 14) }
            if file & ahead & ownPawns != 0 {
                total &-= Score(9, 20)
            } else if (file | neighbors) & ahead & enemyPawns == 0 {
                let relative = us == .white ? row : 7 - row
                var bonus = Self.passedBonus(relative)
                let front = s + (us == .white ? 8 : -8)
                if occupied & Attacks.bit(front) != 0 { bonus = bonus * 2 / 3 }
                total &+= Score(bonus / 2, bonus)
                if relative >= 3 {
                    total.y &+= Int32((Self.distance(enemyKing, front) - Self.distance(ownKing, front)) * 5 * (relative - 2))
                }
            }
        }

        place(.king, ownKing)
        let base = us == .white ? ownKing : ownKing ^ 56
        if base < 16 {
            let ring = Attacks.king(ownKing) | Attacks.bit(ownKing)
            let shield = us == .white ? ring &<< 8 : ring &>> 8
            total.x &+= 11 * Int32(min(3, (shield & ownPawns).nonzeroBitCount))
            if Attacks.file(ownKing) & ownPawns == 0 { total.x &-= 22 }
        }
        return total
    }

    @inline(__always) private static func distance(_ a: Int, _ b: Int) -> Int {
        max(abs((a & 7) - (b & 7)), abs((a &>> 3) - (b &>> 3)))
    }

    /// Contra um rei sozinho, empurra-o para a borda e aproxima o outro rei.
    @inline(__always) private func mopUp(_ p: ChessPosition, _ score: inout Score) {
        for loser in ChessColor.allCases where p.pieces(of: loser) & ~p.kings == 0 {
            let king = p.kingIndex(loser), hunter = p.kingIndex(loser.opposite)
            let file = king & 7, rank = king &>> 3
            let edge = 6 - min(file, 7 - file) - min(rank, 7 - rank)
            let gap = abs(file - (hunter & 7)) + abs(rank - (hunter &>> 3))
            let bonus = Int32(14 * edge + 6 * (14 - gap))
            score.y &+= loser == .black ? bonus : -bonus
        }
    }

    /// Reduz vantagens que quase nunca ganham e valoriza progresso perto dos cinquenta lances.
    @inline(__always) private func scaled(_ total: Int, _ p: ChessPosition) -> Int {
        var total = total
        let winner = p.pieces(of: total > 0 ? .white : .black)
        if p.pawns & winner == 0 {
            func force(_ set: Bitboard) -> Int {
                3 * ((p.knights | p.bishops) & set).nonzeroBitCount + 5 * (p.rooks & set).nonzeroBitCount
                    + 9 * (p.queens & set).nonzeroBitCount
            }
            let onlyKnights = winner & ~(p.kings | p.knights) == 0 && (p.knights & winner).nonzeroBitCount <= 2
            if onlyKnights || force(winner) - force(~winner) <= 3 { total /= 6 }
        }
        if p.halfmoveClock > 40 { total = total * max(0, 140 - p.halfmoveClock) / 100 }
        return total
    }
}
