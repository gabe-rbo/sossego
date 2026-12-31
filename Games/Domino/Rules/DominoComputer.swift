import SuiteCore

/// O que cada nível faz com o que vê.
enum DominoSkill {
    /// Qualquer peça que sirva.
    case random
    /// Guarda variedade na mão e solta carroças e peças pesadas. O erro é um acaso somado à nota de cada peça.
    case careful(error: Double, remembersPasses: Bool)
    /// Imagina este tanto de distribuições possíveis e joga cada uma até o fim.
    case imagining(Int)

    static func of(_ level: ComputerLevel) -> DominoSkill {
        switch level {
        case .iniciante: .random
        case .casual: .careful(error: 9, remembersPasses: false)
        case .intermediario: .careful(error: 1, remembersPasses: true)
        case .forte: .imagining(8)
        case .mestre: .imagining(1500)
        }
    }
}

/// Adversário ou parceiro no dominó. Vê a própria mão e o que passou pela mesa, como qualquer jogador.
public struct DominoComputer: ComputerPlayer {
    public typealias Rules = DominoRules

    public let level: ComputerLevel
    var skill: DominoSkill

    public init(level: ComputerLevel) {
        self.level = level
        skill = .of(level)
    }

    public func chooseMove(
        from table: DominoObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> DominoRules.Move {
        try Task.checkCancellation()
        var plays: [(tile: DominoTile, end: DominoEnd)] = []
        for case .play(let tile, let end) in table.legalMoves {
            // Com as duas pontas iguais, jogar de um lado ou do outro dá no mesmo.
            if end == .right || table.line.left != table.line.right { plays.append((tile, end)) }
        }
        guard let first = plays.first else { return table.legalMoves.first ?? .pass }
        guard plays.count > 1 else { return .play(first.tile, first.end) }

        let index: Int
        switch skill {
        case .random: index = random.int(below: plays.count)
        case .careful(let error, let remembersPasses):
            let guess = remembersPasses ? DominoGuess(table) : nil
            let scores = plays.map { careful($0, table, guess) + Double(random.int(below: 100)) / 100 * error }
            index = scores.indices.max { scores[$0] < scores[$1] }!
        case .imagining(let worlds):
            index = try imagine(plays, table, worlds: worlds, random: &random)
        }
        return .play(plays[index].tile, plays[index].end)
    }

    /// Nota de uma jogada pelo que ela deixa na mão e nas pontas.
    private func careful(
        _ play: (tile: DominoTile, end: DominoEnd), _ table: DominoObservation, _ guess: DominoGuess?
    ) -> Double {
        let ends: [Int]
        if let number = table.line.number(at: play.end), let still = table.line.number(at: play.end == .left ? .right : .left) {
            ends = [play.tile.other(than: number), still]
        } else {
            ends = [play.tile.low, play.tile.high]
        }
        let rest = table.hand.filter { $0 != play.tile }
        var score = Double(play.tile.pips) * 0.25 + (play.tile.isDouble ? 3 : 0)
        for number in Set(ends) { score += Double(rest.count { $0.has(number) }) * 1.5 }
        if table.options.scoring == .ends {
            var line = table.line
            line.place(play.tile, play.end, seat: table.seat)
            score += Double(line.endsPoints) * 0.6
        }
        guard let guess else { return score }
        for seat in table.handCounts.indices where seat != table.seat {
            let isPartner = table.options.team(of: seat) == table.options.team(of: table.seat)
            let missing = Set(ends).count {
                guess.impossible(for: seat) & DominoWorld.suits[$0] == DominoWorld.suits[$0]
            }
            score += Double(missing) * (isPartner ? -1.5 : 1.5)
        }
        return score
    }

    private func imagine(
        _ plays: [(tile: DominoTile, end: DominoEnd)], _ table: DominoObservation, worlds: Int,
        random: inout SeededGenerator
    ) throws -> Int {
        let guess = DominoGuess(table)
        let rules = DominoWorld.Rules(table.options)
        let team = table.options.team(of: table.seat), rivals = Double(rules.teams - 1)
        var totals = [Double](repeating: 0, count: plays.count)
        let clock = ContinuousClock(), start = clock.now
        for round in 0..<worlds {
            try Task.checkCancellation()
            // Só para um Mac muito ocupado: o nível é dado pelo número de mãos imaginadas.
            if round > 8, clock.now - start > .milliseconds(2500) { break }
            let deal = guess.deal(&random)
            var stock = SIMD32<UInt8>(repeating: 0)
            for (index, tile) in deal.stock.enumerated() { stock[index] = UInt8(tile) }
            var hands = deal.hands
            hands[table.seat] = DominoWorld.mask(table.hand)
            let world = DominoWorld(
                hands: hands, stock: stock, stockCount: deal.stock.count,
                ends: (table.line.left ?? 0, table.line.right ?? 0),
                doubles: (table.line.placed.first?.tile.isDouble == true, table.line.placed.last?.tile.isDouble == true),
                turn: table.seat, rules: rules)
            for (index, play) in plays.enumerated() {
                var next = world
                let points = next.play(.init(tile: play.tile.index, end: play.end), isOpening: table.line.isEmpty)
                    ?? next.playout(&random)
                // O que este lado marca a mais que a média dos outros.
                let mine = Double(points[team])
                totals[index] += mine - (Double(points.wrappedSum()) - mine) / rivals
            }
        }
        return totals.indices.max { totals[$0] < totals[$1] }!
    }
}
