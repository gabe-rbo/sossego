import ShogiRules

/// Onde uma peça está: em uma casa ou na mão de alguém.
enum ShogiPlace: Hashable {
    case square(ShogiSquare)
    case hand(ShogiColor, ShogiKind)
}

/// Identidade estável das peças na tela, para cada uma deslizar de onde estava, inclusive até a mão de quem a captura.
/// Depois de `reconcile`, as fichas são exatamente as peças da posição.
struct ShogiTracker {
    struct Token: Identifiable {
        let id: Int
        var piece: ShogiPiece
        var place: ShogiPlace

        var isHeld: Bool { if case .hand = place { true } else { false } }
    }

    private(set) var tokens: [Token] = []
    /// Peças que mudaram de lugar na última atualização, desenhadas por cima.
    private(set) var moved: Set<Int> = []
    private var nextID = 0

    init(_ position: ShogiPosition) { reconcile(to: position) }

    mutating func reconcile(to position: ShogiPosition) {
        var wanted: [(place: ShogiPlace, piece: ShogiPiece)] = position.placed.map { (.square($0.square), $0.piece) }
        for color in ShogiColor.allCases {
            for kind in ShogiKind.droppable {
                for _ in 0..<position.hand(color, kind) { wanted.append((.hand(color, kind), ShogiPiece(kind, color))) }
            }
        }
        var old = tokens
        tokens = []
        moved = []
        claim(from: &old, for: &wanted) { $0.place == $1 && $0.piece == $2 }
        // Andou; foi promovida, posta da mão ou voltou para ela ao desfazer; foi capturada.
        claim(from: &old, for: &wanted) { token, _, piece in token.piece == piece }
        claim(from: &old, for: &wanted) { token, _, piece in token.piece.color == piece.color && token.piece.kind.base == piece.kind.base }
        claim(from: &old, for: &wanted) { token, _, piece in token.piece.kind.base == piece.kind.base }
        for (place, piece) in wanted {
            tokens.append(Token(id: nextID, piece: piece, place: place))
            nextID += 1
        }
        tokens.sort { $0.id < $1.id }
    }

    /// Dá a cada lugar ainda sem ficha a mais próxima das antigas que servem.
    private mutating func claim(
        from old: inout [Token], for wanted: inout [(place: ShogiPlace, piece: ShogiPiece)],
        where matches: (Token, ShogiPlace, ShogiPiece) -> Bool
    ) {
        var rest: [(place: ShogiPlace, piece: ShogiPiece)] = []
        for (place, piece) in wanted {
            func distance(_ index: Int) -> Int {
                guard case .square(let a) = old[index].place, case .square(let b) = place else { return old[index].place == place ? 0 : 100 }
                return abs(a.row - b.row) + abs(a.column - b.column)
            }
            guard let index = old.indices.filter({ matches(old[$0], place, piece) }).min(by: { distance($0) < distance($1) }) else {
                rest.append((place, piece))
                continue
            }
            var token = old.remove(at: index)
            if token.place != place { moved.insert(token.id) }
            (token.piece, token.place) = (piece, place)
            tokens.append(token)
        }
        wanted = rest
    }
}
