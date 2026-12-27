import DamasRules

/// Identidade estável das peças na tela, para cada uma deslizar da casa antiga até a nova.
struct DamasPieceTracker {
    struct Token: Identifiable {
        let id: Int
        var piece: DamasPosition.Piece
        var square: Int
    }

    private(set) var tokens: [Token] = []
    /// A peça que se moveu por último, desenhada por cima.
    private(set) var moved: Int?
    private var nextID = 0

    init(_ position: DamasPosition) { reconcile(to: position) }

    /// Peças paradas ficam com a própria ficha. As que faltam pegam uma ficha solta da mesma cor, de preferência
    /// com a mesma coroa e a mais próxima; ao desfazer, as capturadas voltam com fichas novas.
    mutating func reconcile(to position: DamasPosition) {
        var loose = tokens.filter { position.piece(at: $0.square) != $0.piece }
        var kept = tokens.filter { position.piece(at: $0.square) == $0.piece }
        let taken = Set(kept.map(\.square))
        moved = nil
        for square in 0..<position.geometry.count where !taken.contains(square) {
            guard let piece = position.piece(at: square) else { continue }
            func cost(_ token: Token) -> Int {
                let (a, b) = (position.geometry.point(of: token.square), position.geometry.point(of: square))
                return max(abs(a.row - b.row), abs(a.column - b.column)) + (token.piece.isKing == piece.isKing ? 0 : 20)
            }
            if let index = loose.indices.filter({ loose[$0].piece.color == piece.color })
                .min(by: { cost(loose[$0]) < cost(loose[$1]) }) {
                var token = loose.remove(at: index)
                token.piece = piece
                token.square = square
                moved = token.id
                kept.append(token)
            } else {
                kept.append(Token(id: nextID, piece: piece, square: square))
                nextID += 1
            }
        }
        tokens = kept.sorted { $0.id < $1.id }
    }
}
