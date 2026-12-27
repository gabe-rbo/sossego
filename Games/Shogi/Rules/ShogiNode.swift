import SearchKit

/// A posição como a busca a vê.
struct ShogiNode: SearchPosition {
    typealias Move = ShogiMove

    var position: ShogiPosition
    /// Lances desde a raiz da partida em que ainda vale procurar repetições.
    private(set) var reversiblePlies: Int
    let taste: ShogiTaste

    init(_ position: ShogiPosition, plies: Int, taste: ShogiTaste) {
        self.position = position
        reversiblePlies = min(plies, Self.window)
        self.taste = taste
    }

    /// Peças postas da mão podem refazer uma posição antiga, mas quase sempre em poucos lances.
    private static let window = 16

    var key: UInt64 { position.key }
    var isDrawnByCount: Bool { false }
    var mustPlayNoisy: Bool { position.isInCheck }
    var scoreWithoutMoves: Int { -SearchScore.win }

    func generateMoves(into moves: inout [ShogiMove], noisyOnly: Bool) { position.generate(into: &moves, noisyOnly: noisyOnly) }

    func applying(_ move: ShogiMove) -> ShogiNode {
        var next = self
        next.position = position.applying(move)
        next.reversiblePlies = min(reversiblePlies + 1, Self.window)
        return next
    }

    func isQuiet(_ move: ShogiMove) -> Bool {
        !move.promotes && (move.isDrop || position.board[Int(move.target)] == ShogiPosition.empty)
    }

    func historyIndex(_ move: ShogiMove) -> Int { (position.side.rawValue * 88 + Int(move.source)) * 81 + Int(move.target) }
    static var historySize: Int { 2 * 88 * 81 }

    var evaluation: Int {
        // Sem saída do xeque. O desconto deixa na frente um mate cuja distância a busca conhece.
        if position.isInCheck, !position.hasMoves { return 60 - SearchScore.win }
        let score = taste.score(position)
        return position.side == .black ? score : -score
    }
}

/// Como o computador avalia uma posição.
struct ShogiTaste: Sendable {
    /// Quanto pesa tudo o que não é a conta das peças, em centésimos.
    var position = 100

    /// Valor no tabuleiro e, um pouco maior, na mão, onde a peça pode aparecer em qualquer lugar.
    private static let board: InlineArray<16, Int> = [90, 315, 405, 495, 540, 855, 990, 0, 540, 540, 540, 540, 0, 945, 1395, 0]
    private static let hand: InlineArray<8, Int> = [105, 330, 420, 525, 580, 910, 1060, 0]
    /// Perto do rei adversário, por distância de 0 a 8. Ouro e prata pesam mais.
    private static let attack: InlineArray<9, Int> = [0, 52, 40, 24, 12, 4, 0, 0, 0]
    private static let defense: InlineArray<9, Int> = [0, 38, 24, 10, 2, 0, 0, 0, 0]
    /// Peso de cada tipo no ataque e na defesa, em oitavos.
    private static let attackers: InlineArray<16, Int> = [3, 2, 5, 8, 7, 5, 5, 0, 9, 8, 8, 8, 0, 10, 12, 0]
    private static let defenders: InlineArray<16, Int> = [4, 3, 3, 7, 9, 2, 0, 0, 7, 7, 7, 7, 0, 8, 5, 0]

    /// Nota para quem joga para cima.
    @inline(__always) func score(_ p: ShogiPosition) -> Int {
        var material = 0, place = 0
        let occupied = p.occupied
        for color in 0..<2 {
            let sign = color == 0 ? 1 : -1
            let own = Int(p.kings[color]), other = Int(p.kings[1 - color])
            let (ownRow, ownColumn, otherRow, otherColumn) = (own / 9, own % 9, other / 9, other % 9)
            var total = 0, spots = 0
            for kind in 0..<7 { total += Int(p.hands[color * 8 + kind]) * Self.hand[kind] }
            var rest = p.pieces[color]
            while rest != 0 {
                let square = rest.popFirst(), code = Int(p.board[square]), kind = code & 15
                if kind == 7 { continue }
                total += Self.board[kind]
                let row = square / 9, column = square % 9
                let far = max(abs(row - otherRow), abs(column - otherColumn))
                let near = max(abs(row - ownRow), abs(column - ownColumn))
                spots += (Self.attack[far] * Self.attackers[kind] + Self.defense[near] * Self.defenders[kind]) / 8
                // Linhas avançadas a partir da própria borda.
                let forward = color == 0 ? 8 - row : row
                switch kind {
                case 0: spots += forward >= 5 ? 12 : forward == 4 ? 6 : 0
                case 2: spots -= forward >= 3 && forward < 5 ? 10 : 0
                case 3: spots += forward >= 2 && forward <= 4 ? 10 : 0
                case 5, 6, 13, 14:
                    // Bispo, torre e lança valem o que enxergam.
                    spots += (p.reach(code, from: square, occupied) & ~p.pieces[color]).nonzeroBitCount * (kind == 5 || kind == 13 ? 5 : 4)
                default: break
                }
            }
            // O rei gosta do canto do próprio campo, longe do meio, e foge do ataque se o adversário tem peças na mão.
            let home = color == 0 ? 8 - ownRow : ownRow
            spots += home == 0 ? 20 : home == 1 ? 24 : home == 2 ? -10 : home >= 6 ? 0 : -45
            spots += abs(ownColumn - 4) * 9
            // Casas vizinhas sem dono convidam quem tem peças para pôr.
            var held = 0
            for kind in 1..<7 { held += Int(p.hands[(1 - color) * 8 + kind]) }
            let around = ShogiTables.shared.steps[ShogiKind.king.rawValue * 81 + own]
            spots -= (around & ~p.pieces[color]).nonzeroBitCount * (3 + 3 * min(held, 6))
            material += sign * total
            place += sign * spots
        }
        // Ter a vez vale um pouco.
        let turn = p.side == .black ? 20 : -20
        return max(-14_000, min(14_000, material + (place + turn) * position / 100))
    }
}
