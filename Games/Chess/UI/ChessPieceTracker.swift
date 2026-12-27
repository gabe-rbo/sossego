import ChessRules

/// Identidade estável das peças na tela, para cada uma deslizar da casa antiga até a nova.
/// Depois de `reconcile`, as fichas são exatamente as peças da posição.
struct ChessPieceTracker {
    struct Token: Identifiable {
        let id: Int
        var piece: ChessPiece
        var square: ChessSquare
    }

    private(set) var tokens: [Token] = []
    /// Peças que mudaram de casa na última atualização, desenhadas por cima.
    private(set) var moved: Set<Int> = []
    private var position: ChessPosition?
    private var nextID = 0

    init(_ position: ChessPosition) {
        reconcile(to: position)
    }

    /// Deixa por cima a peça que volta depois de um arrasto recusado.
    mutating func raise(_ square: ChessSquare) {
        moved = Set(tokens.filter { $0.square == square }.map(\.id))
    }

    mutating func reconcile(to position: ChessPosition) {
        guard position != self.position else { return }
        self.position = position
        var old = tokens
        var wanted = position.pieces
        tokens = []
        moved = []

        claim(from: &old, for: &wanted) { $0.square == $1 && $0.piece == $2 }
        claim(from: &old, for: &wanted) { token, _, piece in token.piece == piece }
        // Promoção, ou a volta dela ao desfazer: peão e peça da mesma cor em fileiras vizinhas.
        claim(from: &old, for: &wanted) { token, square, piece in
            token.piece.color == piece.color
                && (token.piece.kind == .pawn) != (piece.kind == .pawn)
                && token.piece.kind != .king && piece.kind != .king
                && abs(token.square.rank - square.rank) == 1 && abs(token.square.file - square.file) <= 1
        }
        for (square, piece) in wanted {
            tokens.append(Token(id: nextID, piece: piece, square: square))
            nextID += 1
        }
    }

    /// Dá a cada casa ainda sem ficha a mais próxima das fichas antigas que servem.
    private mutating func claim(
        from old: inout [Token], for wanted: inout [(square: ChessSquare, piece: ChessPiece)],
        where matches: (Token, ChessSquare, ChessPiece) -> Bool
    ) {
        var rest: [(square: ChessSquare, piece: ChessPiece)] = []
        for (square, piece) in wanted {
            func distance(_ index: Int) -> Int {
                abs(old[index].square.file - square.file) + abs(old[index].square.rank - square.rank)
            }
            guard let index = old.indices.filter({ matches(old[$0], square, piece) })
                .min(by: { distance($0) < distance($1) })
            else {
                rest.append((square, piece))
                continue
            }
            var token = old.remove(at: index)
            if token.square != square { moved.insert(token.id) }
            token.piece = piece
            token.square = square
            tokens.append(token)
        }
        wanted = rest
    }
}
