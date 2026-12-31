import SuiteCore

/// Uma rodada com todas as mãos conhecidas, em bits. O computador imagina várias destas, coerentes com o que viu.
struct DominoWorld {
    /// Os pontos que cada lado fez até o fim da rodada.
    typealias Value = SIMD4<Int32>

    /// Peças de cada lugar; a peça `i` de `DominoTile.all` é o bit `i`.
    var hands: SIMD4<UInt32>
    /// Peças a comprar, na ordem; a próxima é a de número `stockCount - 1`.
    var stock: SIMD32<UInt8>
    var stockCount: Int
    /// Números das pontas.
    var ends: (left: Int, right: Int)
    /// Se há uma carroça em cada ponta, que conta os dois lados.
    var doubles = (left: false, right: false)
    /// O que já se marcou pelas pontas, desde a posição imaginada.
    var gains = Value.zero
    var turn: Int
    let rules: Rules

    struct Rules {
        let seats: Int
        let teams: Int
        let canDraw: Bool
        let drawsOne: Bool
        let usesPips: Bool
        let usesEnds: Bool
        let countsByPlayer: Bool
        let lockerLoses: Bool

        init(_ options: DominoOptions) {
            seats = options.seatCount
            teams = options.table.teamCount
            canDraw = options.canDraw
            drawsOne = options.stock == .drawOne
            usesPips = options.scoring != .strikes
            usesEnds = options.scoring == .ends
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
    mutating func play(_ play: Play, isOpening: Bool = false) -> Value? {
        let tile = DominoTile.all[play.tile]
        // Na mesa vazia, a peça se encaixa nela mesma.
        if isOpening {
            ends = (tile.low, tile.low)
            doubles.left = tile.isDouble
        }
        let (left, right) = ends
        if rules.usesEnds { gains[turn % rules.teams] += isOpening ? Self.scored(tile.pips) : points(for: play) }
        hands[turn] &= ~(1 << UInt32(play.tile))
        if play.end == .left {
            (ends.left, doubles.left) = (tile.other(than: left), tile.isDouble)
        } else {
            (ends.right, doubles.right) = (tile.other(than: right), tile.isDouble)
        }
        if hands[turn] == 0 {
            let kind: DominoResult.Kind = tile.isDouble ? (left == right ? .crossed : .double)
                : left != right && tile.has(left) && tile.has(right) ? .bothEnds : .simple
            return value(of: turn % rules.teams, kind)
        }
        let seat = turn
        turn = (turn + 1) % rules.seats
        return isStuck ? blocked(by: seat) : nil
    }

    private static func scored(_ sum: Int) -> Int32 { sum % 5 == 0 ? Int32(sum) : 0 }

    /// O que as pontas dão depois desta jogada.
    @inline(__always) private func points(for play: Play) -> Int32 {
        let tile = DominoTile.all[play.tile], isLeft = play.end == .left
        let new = tile.other(than: isLeft ? ends.left : ends.right) * (tile.isDouble ? 2 : 1)
        let still = isLeft ? ends.right * (doubles.right ? 2 : 1) : ends.left * (doubles.left ? 2 : 1)
        return Self.scored(new + still)
    }

    private func value(of team: Int, _ kind: DominoResult.Kind) -> Value {
        var points = Int32(kind.points)
        if rules.usesPips {
            points = 0
            for seat in 0..<rules.seats where seat % rules.teams != team { points += Self.pips(hands[seat]) }
            if rules.usesEnds { points -= points % 5 }
        }
        var total = gains
        total[team] += points
        return total
    }

    private func blocked(by locker: Int) -> Value {
        var totals = Value(repeating: rules.countsByPlayer ? .max : 0)
        for seat in 0..<rules.seats {
            let team = seat % rules.teams, pips = Self.pips(hands[seat])
            totals[team] = rules.countsByPlayer ? min(totals[team], pips) : totals[team] + pips
        }
        var least = Int32.max, winner = -1, ties = 0
        for team in 0..<rules.teams { least = min(least, totals[team]) }
        for team in 0..<rules.teams where totals[team] == least { ties += 1 }
        for team in 0..<rules.teams where totals[team] == least {
            if ties > 1, rules.lockerLoses, team == locker % rules.teams { continue }
            // Ainda empatado: ninguém marca.
            if winner >= 0 { return gains }
            winner = team
        }
        return value(of: winner, .blocked)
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
                var score = Int32(kept * 8 + (tile.isDouble ? 14 : 0) + tile.pips) + Int32(dice & 15)
                if rules.usesEnds { score += 3 * here.points(for: play) }
                dice >>= 4
                if score > best.score { best = (score, play) }
            }
            if let end = here.play(best.play) { return end }
        }
    }
}
