import CardCore
import SuiteCore

/// Um torneio reduzido ao que decide o resultado: fichas, pontos e o sapato. Serve para jogar o fim da partida milhares
/// de vezes.
struct BlackjackSimulation {
    struct Hand {
        var value = HandValue()
        var count = 0
        var bet: Int
        var isSplit = false
        var isDone = false
        var isSurrendered = false
        var isNatural: Bool { !isSplit && count == 2 && value.total == 21 }
    }

    struct Seat {
        var chips: Int
        var bet: Int?
        var insurance = 0
        var hands: [Hand] = []
        var total: Int { chips + hands.reduce(insurance) { $0 + $1.bet } }
    }

    let options: BlackjackOptions
    let chart: BlackjackChart
    var seats: [Seat]
    var first: Int
    var round: Int
    /// Quem está na vez e, se já é hora de jogar, em que mão.
    var turn: Int
    var handIndex = 0
    var isBetting: Bool
    var up = 0
    /// A carta fechada já foi conferida.
    var hasPeeked = false
    private var deck: [UInt8]
    private var drawn = 0

    init(_ seen: BlackjackObservation, chart: BlackjackChart, unseen: [Card]) {
        options = seen.options
        self.chart = chart
        seats = seen.players.map { player in
            Seat(chips: player.chips, bet: player.bet, insurance: player.insurance, hands: player.hands.map {
                Hand(value: $0.value, count: $0.cards.count, bet: $0.bet, isSplit: $0.isSplit, isDone: $0.isDone,
                     isSurrendered: $0.outcome == .surrender)
            })
        }
        (first, round, turn, handIndex) = (seen.first, seen.roundNumber, seen.turn, seen.handIndex)
        isBetting = seen.phase == .bet
        up = seen.dealer.first?.points ?? 0
        hasPeeked = seen.hasPeeked
        deck = unseen.map { UInt8($0.points) }
    }

    mutating func shuffle(_ random: inout SeededGenerator) {
        random.shuffle(&deck)
        drawn = 0
    }

    private mutating func take() -> Int {
        // Um sapato que acaba recomeça na mesma ordem: raro, e sem peso na conta.
        if drawn == deck.count { drawn = 0 }
        defer { drawn += 1 }
        return Int(deck[drawn])
    }

    private var order: [Int] { (0..<seats.count).map { (first + $0) % seats.count } }

    // MARK: Uma partida até o fim

    /// Joga o que falta da rodada, depois as outras, e diz quanto da vitória cabe a `seat`.
    mutating func finish(for seat: Int, edge: Double) -> Double {
        if isBetting { betting(edge) } else { finishRound() }
        while round < options.rounds, seats.count(where: { $0.chips >= 10 }) > 1, seats[seat].chips >= 10 {
            round += 1
            repeat { first = (first + 1) % seats.count } while seats[first].chips < 10
            turn = first
            isBetting = true
            for index in seats.indices { seats[index].bet = nil }
            betting(edge)
        }
        let best = seats.map(\.chips).max()!
        return seats[seat].chips == best ? 1 / Double(seats.count { $0.chips == best }) : 0
    }

    private mutating func betting(_ edge: Double) {
        let order = order
        for seat in order[order.firstIndex(of: turn)!...] where seats[seat].bet == nil && seats[seat].chips >= 10 {
            seats[seat].bet = planBet(for: seat, edge: edge)
        }
        dealRound()
    }

    /// Quanto apostar olhando só o placar: quem está atrás no fim precisa alcançar, quem está na frente cobre os outros.
    func planBet(for seat: Int, edge: Double) -> Int {
        let mine = seats[seat].chips, limit = min(BlackjackOptions.maxBet, mine / 10 * 10)
        func rounded(_ amount: Int) -> Int { max(10, min(limit, (amount + 9) / 10 * 10)) }
        let left = options.rounds - round + 1
        let rivals = seats.indices.filter { $0 != seat }
        guard let best = rivals.map({ seats[$0].chips }).max() else { return rounded(edge > 0 ? 100 : 50) }
        // O que o mais perigoso terá se ganhar o que já apostou.
        let reach = rivals.map { seats[$0].chips + (seats[$0].bet ?? 0) }.max()!
        if left == 1 {
            if mine <= reach { return rounded(reach - mine + 10) }
            return rounded(min(mine - best - 10, 200))
        }
        if left <= 5 {
            if mine < best { return rounded(max(60, 2 * (best - mine) / left)) }
            return rounded(mine - best > 300 ? 10 : 50)
        }
        return rounded(edge > 0.005 ? 200 : 80)
    }

    private mutating func dealRound() {
        isBetting = false
        hasPeeked = false
        for seat in seats.indices {
            seats[seat].hands = []
            guard let bet = seats[seat].bet else { continue }
            seats[seat].chips -= bet
            var hand = Hand(bet: bet)
            for _ in 0..<2 { hand.value.add(take()) }
            hand.count = 2
            seats[seat].hands = [hand]
        }
        up = take()
        turn = order.first { !seats[$0].hands.isEmpty }!
        handIndex = 0
        finishRound()
    }

    /// Joga do lugar da vez em diante e paga.
    mutating func finishRound() {
        var hole: Int?
        if options.holeCard {
            hole = take()
            let isNatural = up + hole! == 11 && (up == 1 || hole == 1)
            if isNatural {
                if !hasPeeked { return settle(HandValue().adding(up).adding(hole!), count: 2) }
                while up + hole! == 11, up == 1 || hole == 1 { hole = take() }
            }
        }
        let order = order
        for seat in order[order.firstIndex(of: turn)!...] {
            var index = seat == turn ? handIndex : 0
            while index < seats[seat].hands.count {
                playHand(index, of: seat)
                index += 1
            }
        }
        var bank = HandValue().adding(up), count = 1
        if let hole { (bank, count) = (bank.adding(hole), 2) }
        let isNeeded = seats.contains { $0.hands.contains { !$0.value.isBust && !$0.isSurrendered && !$0.isNatural } }
        if count == 1 { (bank, count) = (bank.adding(take()), 2) }
        while isNeeded, bank.total < 17 || bank.total == 17 && bank.isSoft && options.hitsSoft17 {
            bank.add(take())
            count += 1
        }
        settle(bank, count: count)
    }

    private mutating func playHand(_ index: Int, of seat: Int) {
        while !seats[seat].hands[index].isDone {
            let hand = seats[seat].hands[index]
            if hand.count == 1 {
                act(.hit, on: index, of: seat)
                continue
            }
            if hand.value.total >= 21 { return }
            let isFirst = hand.count == 2, canPay = seats[seat].chips >= hand.bet
            if isFirst, canPay, hand.value.hard % 2 == 0, !hand.isSplit, let pair = pair(hand.value), chart.splits(pair, up: up) {
                act(.split, on: index, of: seat)
                continue
            }
            let canDouble = isFirst && canPay && (!hand.isSplit || options.doublesAfterSplit)
            act(chart.action(hand.value, up: up, canDouble: canDouble), on: index, of: seat)
        }
    }

    /// Sem guardar as cartas, só se reconhece um par de ases; os outros contam como mãos comuns.
    private func pair(_ value: HandValue) -> Int? { value.hasAce && value.hard == 2 ? 1 : nil }

    mutating func act(_ action: BlackjackOdds.Action, on index: Int, of seat: Int) {
        switch action {
        case .stand: seats[seat].hands[index].isDone = true
        case .hit, .double:
            if action == .double {
                seats[seat].chips -= seats[seat].hands[index].bet
                seats[seat].hands[index].bet *= 2
                seats[seat].hands[index].isDone = true
            }
            seats[seat].hands[index].value.add(take())
            seats[seat].hands[index].count += 1
        case .surrender:
            seats[seat].hands[index].isSurrendered = true
            seats[seat].hands[index].isDone = true
        case .split:
            let old = seats[seat].hands[index], points = old.value.hard / 2
            seats[seat].chips -= old.bet
            var half = Hand(value: HandValue().adding(points), count: 1, bet: old.bet, isSplit: true)
            var other = half
            if points == 1 {
                half.value.add(take())
                other.value.add(take())
                (half.count, other.count, half.isDone, other.isDone) = (2, 2, true, true)
            }
            seats[seat].hands[index] = half
            seats[seat].hands.insert(other, at: index + 1)
        }
    }

    private mutating func settle(_ bank: HandValue, count: Int) {
        let hasNatural = count == 2 && bank.total == 21
        for seat in seats.indices {
            var back = hasNatural ? 3 * seats[seat].insurance : 0
            for hand in seats[seat].hands {
                if hand.isSurrendered { back += hasNatural ? 0 : hand.bet / 2 }
                else if hand.value.isBust { continue }
                else if hand.isNatural { back += hand.bet + (hasNatural ? 0 : options.payout.prize(hand.bet)) }
                else if hasNatural { continue }
                else if bank.isBust || hand.value.total > bank.total { back += 2 * hand.bet }
                else if hand.value.total == bank.total { back += hand.bet }
            }
            seats[seat].chips += back
            (seats[seat].hands, seats[seat].insurance) = ([], 0)
        }
    }
}
