import CardCore

/// O valor esperado de cada decisão, em apostas, para uma composição do sapato.
///
/// As chances são calculadas como se cada carta voltasse ao sapato. Com dois baralhos ou mais o erro é pequeno, e a conta
/// inteira cabe em microssegundos.
struct BlackjackOdds {
    /// Como a mão da banca termina. As posições de 0 a 4 são os totais de 17 a 21.
    struct Dealer {
        var totals = SIMD8<Double>(repeating: 0)
        var bust = 0.0
        var natural = 0.0
    }

    enum Action: UInt8 { case stand, hit, double, split, surrender }

    let options: BlackjackOptions
    /// Chance de a próxima carta valer 1 (o ás) a 10, da posição 0 à 9.
    let chances: [Double]

    init(options: BlackjackOptions, unseen: some Sequence<Card>) {
        var counts = [Double](repeating: 0, count: 10)
        for card in unseen { counts[card.points - 1] += 1 }
        let total = max(1, counts.reduce(0, +))
        self.options = options
        chances = counts.map { $0 / total }
    }

    /// A banca com esta carta aberta, já sabendo que não tem blackjack quando ela confere antes.
    func dealer(showing up: Int) -> Dealer {
        var result = Dealer()
        let completing = up == 1 ? 10 : up == 10 ? 1 : 0
        let isChecked = options.holeCard && completing > 0
        let scale = isChecked ? 1 / max(1e-9, 1 - chances[completing - 1]) : 1
        for points in 1...10 {
            let chance = chances[points - 1] * scale
            if points == completing {
                if !isChecked { result.natural += chance }
            } else if chance > 0 {
                finish(HandValue().adding(up).adding(points), chance, &result)
            }
        }
        return result
    }

    private func finish(_ value: HandValue, _ chance: Double, _ result: inout Dealer) {
        if value.isBust { return result.bust += chance }
        let total = value.total
        if total > 17 || total == 17 && !(value.isSoft && options.hitsSoft17) { return result.totals[total - 17] += chance }
        for points in 1...10 where chances[points - 1] > 0 {
            finish(value.adding(points), chance * chances[points - 1], &result)
        }
    }

    /// Os valores contra uma carta aberta, guardados à medida que aparecem.
    struct Table {
        let odds: BlackjackOdds
        let dealer: Dealer
        private var best = [Double?](repeating: nil, count: 64)

        init(_ odds: BlackjackOdds, up: Int) {
            self.odds = odds
            dealer = odds.dealer(showing: up)
        }

        func stand(_ value: HandValue) -> Double {
            if value.isBust { return -1 }
            var result = dealer.bust - dealer.natural
            for index in 0..<5 {
                let bank = index + 17
                result += value.total > bank ? dealer.totals[index] : value.total < bank ? -dealer.totals[index] : 0
            }
            return result
        }

        mutating func hit(_ value: HandValue) -> Double {
            var result = 0.0
            for points in 1...10 where odds.chances[points - 1] > 0 {
                result += odds.chances[points - 1] * goOn(value.adding(points))
            }
            return result
        }

        /// Parar ou pedir, o que for melhor.
        mutating func goOn(_ value: HandValue) -> Double {
            if value.isBust { return -1 }
            let key = value.hard * 2 + (value.hasAce ? 1 : 0)
            if let known = best[key] { return known }
            let result = value.total == 21 ? stand(value) : max(stand(value), hit(value))
            best[key] = result
            return result
        }

        func double(_ value: HandValue) -> Double {
            var result = 0.0
            for points in 1...10 { result += odds.chances[points - 1] * stand(value.adding(points)) }
            return 2 * result
        }

        /// As duas mãos de um par, sem contar que ele pode se dividir outra vez.
        mutating func split(_ points: Int) -> Double {
            let options = odds.options
            var result = 0.0
            for next in 1...10 where odds.chances[next - 1] > 0 {
                let value = HandValue().adding(points).adding(next)
                var gain = points == 1 ? stand(value) : goOn(value)
                if points != 1, options.doublesAfterSplit, options.doubling.allows(value) { gain = max(gain, double(value)) }
                result += odds.chances[next - 1] * gain
            }
            return 2 * result
        }

        mutating func choose(_ value: HandValue, pair: Int?, canDouble: Bool, canSurrender: Bool) -> (action: Action, value: Double) {
            var best = (action: Action.stand, value: stand(value))
            func consider(_ action: Action, _ value: Double) { if value > best.value + 1e-9 { best = (action, value) } }
            consider(.hit, hit(value))
            if canDouble { consider(.double, double(value)) }
            if let pair { consider(.split, split(pair)) }
            if canSurrender { consider(.surrender, -0.5) }
            return best
        }
    }

    /// Quanto rende, em média, uma rodada inteira bem jogada: a vantagem de quem aposta, quase sempre negativa.
    func edge() -> Double {
        var result = 0.0
        for up in 1...10 where chances[up - 1] > 0 {
            var table = Table(self, up: up)
            // A banca com blackjack leva tudo, menos o empate com outro.
            let natural = options.holeCard ? (up == 1 ? chances[9] : up == 10 ? chances[0] : 0) : 0
            for a in 1...10 {
                for b in a...10 {
                    let chance = chances[up - 1] * chances[a - 1] * chances[b - 1] * (a == b ? 1 : 2)
                    if chance == 0 { continue }
                    let value = HandValue().adding(a).adding(b)
                    if value.total == 21 {
                        result += chance * (1 - natural) * (1 - table.dealer.natural) * Double(options.payout.prize(10)) / 10
                    } else {
                        let gain = table.choose(value, pair: a == b ? a : nil, canDouble: options.doubling.allows(value),
                                                canSurrender: options.surrenders).value
                        result += chance * ((1 - natural) * gain - natural)
                    }
                }
            }
        }
        return result
    }
}

/// A decisão da estratégia básica para cada mão e carta aberta, já calculada: as simulações a consultam milhares de vezes.
struct BlackjackChart {
    typealias Action = BlackjackOdds.Action
    private var hands: [Action] = []
    private var pairs: [Bool] = []

    init(_ odds: BlackjackOdds) {
        for up in 1...10 {
            var table = BlackjackOdds.Table(odds, up: up)
            for hard in 0..<22 {
                for ace in [false, true] {
                    var value = HandValue()
                    if ace { value.add(1) }
                    let isPossible = hard >= 2
                    if isPossible { value.add(hard - value.hard) }
                    for canDouble in [false, true] {
                        hands.append(!isPossible || value.total >= 21 ? .stand : table.choose(
                            value, pair: nil, canDouble: canDouble && odds.options.doubling.allows(value), canSurrender: false).action)
                    }
                }
            }
            for points in 1...10 {
                let value = HandValue().adding(points).adding(points)
                pairs.append(table.choose(value, pair: points, canDouble: odds.options.doubling.allows(value), canSurrender: false)
                    .action == .split)
            }
        }
    }

    func action(_ value: HandValue, up: Int, canDouble: Bool) -> Action {
        hands[((up - 1) * 22 + value.hard) * 4 + (value.hasAce ? 2 : 0) + (canDouble ? 1 : 0)]
    }

    func splits(_ points: Int, up: Int) -> Bool { pairs[(up - 1) * 10 + points - 1] }
}
