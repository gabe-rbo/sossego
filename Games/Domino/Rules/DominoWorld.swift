import SuiteCore

/// Uma rodada com todas as mãos conhecidas, em bits. O computador imagina várias destas, coerentes com o que viu.
struct DominoWorld {
    /// O valor de uma rodada para os lugares pares. O dos ímpares é o oposto.
    typealias Value = Int32

    /// Peças de cada lugar; a peça `i` de `DominoTile.all` é o bit `i`.
    var hands: SIMD4<UInt32>
    /// Peças a comprar, na ordem; a próxima é a de número `stockCount - 1`.
    var stock: SIMD32<UInt8>
    var stockCount: Int
    /// Números das pontas.
    var ends: (left: Int, right: Int)
    var turn: Int
    let rules: Rules

    struct Rules {
        let seats: Int
        let canDraw: Bool
        let drawsOne: Bool
        let usesPips: Bool
        let countsByPlayer: Bool
        let lockerLoses: Bool

        init(_ options: DominoOptions) {
            seats = options.seatCount
            canDraw = options.canDraw
            drawsOne = options.stock == .drawOne
            usesPips = options.scoring == .pips
            countsByPlayer = options.blockedCount == .player
            lockerLoses = options.blockedTie == .lockerLoses
        }
    }

    // MARK: Tabelas

    /// As peças que têm cada número.
    static let suits: [UInt32] = (0...6).map { number in
        DominoTile.all.reduce(0) { $1.has(number) ? $0 | 1 << UInt32($1.index) : $0 }
    }
    static let tilePips: [Int32] = DominoTile.all.map { Int32($0.pips) }

    static func mask(_ tiles: some Sequence<DominoTile>) -> UInt32 { tiles.reduce(0) { $0 | 1 << UInt32($1.index) } }

    static func pips(_ mask: UInt32) -> Int32 {
        var rest = mask, sum: Int32 = 0
        while rest != 0 {
            sum += tilePips[rest.trailingZeroBitCount]
            rest &= rest - 1
        }
        return sum
    }

    // MARK: Jogo

    var fitting: UInt32 { Self.suits[ends.left] | Self.suits[ends.right] }

    struct Play {
        let tile: Int
        let end: DominoEnd
    }

    /// Compra até poder jogar e devolve as peças que servem. Vazio quando passa a vez.
    mutating func drawIfNeeded() -> UInt32 {
        var playable = hands[turn] & fitting
        guard rules.canDraw else { return playable }
        while playable == 0, stockCount > 0 {
            stockCount -= 1
            hands[turn] |= 1 << UInt32(stock[stockCount])
            playable = hands[turn] & fitting
            if rules.drawsOne { break }
        }
        return playable
    }

    /// Joga e devolve o valor da rodada se ela acabou.
    mutating func play(_ play: Play) -> Value? {
        let tile = DominoTile.all[play.tile], (left, right) = ends
        hands[turn] &= ~(1 << UInt32(play.tile))
        if play.end == .left { ends.left = tile.other(than: left) } else { ends.right = tile.other(than: right) }
        if hands[turn] == 0 {
            let kind: DominoResult.Kind = tile.isDouble ? (left == right ? .crossed : .double)
                : left != right && tile.has(left) && tile.has(right) ? .bothEnds : .simple
            return value(of: turn & 1, kind)
        }
        let seat = turn
        turn = (turn + 1) % rules.seats
        return isStuck ? blocked(by: seat) : nil
    }

    private func value(of team: Int, _ kind: DominoResult.Kind) -> Value {
        var points = Int32(kind.points)
        if rules.usesPips {
            points = 0
            for seat in 0..<rules.seats where seat & 1 != team { points += Self.pips(hands[seat]) }
        }
        return team == 0 ? points : -points
    }

    private func blocked(by locker: Int) -> Value {
        var totals: (Int32, Int32)
        if rules.countsByPlayer, rules.seats == 4 {
            totals = (min(Self.pips(hands[0]), Self.pips(hands[2])), min(Self.pips(hands[1]), Self.pips(hands[3])))
        } else {
            totals = (Self.pips(hands[0]) + Self.pips(hands[2]), Self.pips(hands[1]) + Self.pips(hands[3]))
        }
        if totals.0 == totals.1 { return rules.lockerLoses ? value(of: 1 - locker & 1, .blocked) : 0 }
        return value(of: totals.0 < totals.1 ? 0 : 1, .blocked)
    }

    /// Chama `body` com cada jogada diferente.
    @inline(__always) func forEachPlay(_ playable: UInt32, _ body: (Play) -> Void) {
        var rest = playable
        while rest != 0 {
            let tile = rest.trailingZeroBitCount
            rest &= rest - 1
            if Self.suits[ends.right] >> UInt32(tile) & 1 == 1 { body(Play(tile: tile, end: .right)) }
            if ends.left != ends.right, Self.suits[ends.left] >> UInt32(tile) & 1 == 1 {
                body(Play(tile: tile, end: .left))
            }
        }
    }

    // MARK: Até o fim

    private var isStuck: Bool {
        var all = UInt32(0)
        for index in 0..<rules.seats { all |= hands[index] }
        return all & fitting == 0 && !(rules.canDraw && stockCount > 0)
    }

    /// Joga até o fim com cada lugar seguindo o bom senso, com um pouco de acaso.
    func playout(_ random: inout SeededGenerator) -> Value {
        var here = self
        while true {
            let playable = here.drawIfNeeded()
            if playable == 0 {
                // A última peça do monte pode não servir a ninguém.
                if here.isStuck { return here.blocked(by: here.turn) }
                here.turn = (here.turn + 1) % here.rules.seats
                continue
            }
            let hand = here.hands[here.turn], ends = here.ends
            var best = (score: Int32.min, play: Play(tile: 0, end: .right))
            var dice = random.next()
            here.forEachPlay(playable) { play in
                let tile = DominoTile.all[play.tile]
                let number = tile.other(than: play.end == .left ? ends.left : ends.right)
                // Ficar com peças que servem nas novas pontas, soltar carroças e peças pesadas.
                let kept = (hand & Self.suits[number]).nonzeroBitCount
                let score = Int32(kept * 8 + (tile.isDouble ? 14 : 0) + tile.pips) + Int32(dice & 15)
                dice >>= 4
                if score > best.score { best = (score, play) }
            }
            if let end = here.play(best.play) { return end }
        }
    }
}
