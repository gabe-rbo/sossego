import CardCore
import SuiteCore

/// Como um nível joga.
@_spi(Tuning) public struct PoquerSkill: Sendable {
    public enum Style: Sendable {
        /// Gosta das próprias cartas e paga quase tudo.
        case hunch
        /// Compara a chance de ganhar com o preço, como se os outros tivessem qualquer mão.
        case odds
        /// Imagina a mão dos outros pelo que apostaram e escolhe o que rende mais.
        case ranges
    }

    public var style: Style
    /// Quantas vezes imagina o resto da mão antes de decidir.
    public var worlds: Int
    /// Chance em cem de decidir à toa.
    public var slips: Int
    /// Escolhe bem as mãos com que entra e aposta de acordo com o pote.
    public var isDisciplined = false
    /// Com quantas mãos vistas o que se lembra de alguém pesa tanto quanto o que se espera de um desconhecido. `nil`: não
    /// repara em ninguém.
    public var memory: Double?
    /// Antes do flop, olha quantos ainda vão falar e quanto quem aumentou costuma aumentar.
    public var minds = false

    public static func of(_ level: ComputerLevel) -> PoquerSkill {
        switch level {
        case .iniciante: PoquerSkill(style: .hunch, worlds: 0, slips: 15)
        case .casual: PoquerSkill(style: .odds, worlds: 200, slips: 10)
        case .intermediario: PoquerSkill(style: .odds, worlds: 400, slips: 3, isDisciplined: true)
        case .forte: PoquerSkill(style: .ranges, worlds: 400, slips: 12)
        case .mestre: PoquerSkill(style: .ranges, worlds: 1500, slips: 0, memory: 20, minds: true)
        }
    }
}

/// O adversário no pôquer. Só usa as próprias cartas, a mesa e o que todos fizeram à vista.
public struct PoquerComputer: ComputerPlayer {
    public typealias Rules = PoquerRules

    let skill: PoquerSkill

    public init(level: ComputerLevel) { skill = .of(level) }

    @_spi(Tuning) public init(skill: PoquerSkill) { self.skill = skill }

    public func chooseMove(
        from observation: PoquerObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> PoquerRules.Move {
        try Task.checkCancellation()
        let seen = observation
        if seen.isOver { return .nextHand }
        if random.chance(skill.slips, in: 100) { return seen.cost == 0 ? .check : random.chance(2, in: 3) ? .call : .fold }
        return switch skill.style {
        case .hunch: hunch(seen, &random)
        case .odds: try odds(seen, &random)
        case .ranges: try ranges(seen, &random)
        }
    }

    // MARK: Apostas

    private func pass(_ seen: PoquerObservation) -> PoquerRules.Move { seen.cost == 0 ? .check : .fold }
    private func stay(_ seen: PoquerObservation) -> PoquerRules.Move { seen.cost == 0 ? .check : .call }

    /// Aumenta para perto de `amount`, ou só paga se não puder.
    private func raise(to amount: Double, _ seen: PoquerObservation) -> PoquerRules.Move {
        guard let target = Self.target(amount, seen) else { return stay(seen) }
        return .raise(to: target)
    }

    /// Um valor permitido, múltiplo da menor ficha. Quem poria quase tudo põe tudo.
    private static func target(_ amount: Double, _ seen: PoquerObservation) -> Int? {
        guard let range = seen.raiseRange else { return nil }
        let chip = PoquerOptions.chip, mine = seen.players[seen.seat], all = mine.bet + mine.chips
        let rounded = Int(min(amount, 1e7) / Double(chip)) * chip
        if range.upperBound == all, Double(rounded - mine.bet) > 0.7 * Double(mine.chips) { return all }
        return max(range.lowerBound, min(range.upperBound, rounded))
    }

    /// Para quanto vai a aposta com esta fração do pote, depois de pagar.
    private func share(_ fraction: Double, _ seen: PoquerObservation) -> Double {
        Double(seen.bet) + fraction * Double(seen.pot + seen.cost)
    }

    private func rivals(_ seen: PoquerObservation) -> [Int] {
        seen.players.indices.filter { $0 != seen.seat && seen.isDealt[$0] && !seen.players[$0].hasFolded }
    }

    private func mask(_ seen: PoquerObservation) -> UInt64 { seen.players[seen.seat].cards.reduce(0) { $0 | $1.bit } }

    // MARK: Os três jeitos de jogar

    private func hunch(_ seen: PoquerObservation, _ random: inout SeededGenerator) -> PoquerRules.Move {
        let cards = seen.players[seen.seat].cards, chips = seen.players[seen.seat].chips
        let category = seen.board.count >= 3 ? HandRank(cards + seen.board).category.rawValue : cards[0].rank == cards[1].rank ? 1 : 0
        if category >= 2, random.chance(1, in: 2) { return raise(to: share(0.5, seen), seen) }
        if category >= 1 || seen.cost == 0 { return stay(seen) }
        // Com pouca coisa, paga barato e às vezes paga caro.
        let isCheap = seen.cost <= max(2 * seen.bigBlind, chips / 10)
        return random.chance(isCheap ? 80 : 25, in: 100) ? .call : .fold
    }

    private func odds(_ seen: PoquerObservation, _ random: inout SeededGenerator) throws -> PoquerRules.Move {
        let rivals = rivals(seen), hand = mask(seen), board = seen.board.reduce(0) { $0 | $1.bit }
        if skill.isDisciplined, seen.street == .preflop { return enter(seen, hand, rivals, &random) }
        var wins = 0.0
        for world in 0..<skill.worlds {
            if world % 64 == 0 { try Task.checkCancellation() }
            var used = hand | board
            let final = board | PoquerCombos.draw(5 - seen.board.count, &used, &random), mine = HandRank(mask: hand | final)
            var ties = 1.0
            for _ in rivals {
                let other = HandRank(mask: PoquerCombos.draw(2, &used, &random) | final)
                if other > mine { ties = 0; break }
                if other == mine { ties += 1 }
            }
            if ties > 0 { wins += 1 / ties }
        }
        let equity = wins / Double(skill.worlds), price = Double(seen.cost) / Double(max(1, seen.pot + seen.cost))
        let fair = 1 / Double(rivals.count + 1)
        guard skill.isDisciplined else {
            if equity > 0.3 + 0.8 * fair, random.chance(1, in: 2) { return raise(to: share(0.5, seen), seen) }
            return equity > price ? stay(seen) : pass(seen)
        }
        // Quem aposta costuma ter mais que uma mão qualquer.
        let needed = price + (seen.cost > 0 ? 0.08 + 0.05 * Double(seen.raises) : 0)
        if equity > max(needed + 0.12, 0.35 + fair * 0.55), seen.raises < 3 { return raise(to: share(0.7, seen), seen) }
        if seen.cost == 0, seen.street != .river, equity > 0.3, random.chance(15, in: 100) { return raise(to: share(0.5, seen), seen) }
        return equity > needed ? stay(seen) : pass(seen)
    }

    /// Antes do flop, uma tabela: mãos melhores para falar cedo ou enfrentar um aumento.
    private func enter(
        _ seen: PoquerObservation, _ hand: UInt64, _ rivals: [Int], _ random: inout SeededGenerator
    ) -> PoquerRules.Move {
        let place = PoquerCombos.preflop[PoquerCombos.masks.firstIndex(of: hand)!], blind = Double(seen.bigBlind)
        let opens = rivals.count == 1 ? 0.6 : rivals.count == 2 ? 0.4 : 0.25
        if seen.raises == 0 {
            if place > 1 - opens { return raise(to: 3 * blind, seen) }
            return seen.cost * 2 <= seen.bigBlind && place > 0.35 ? stay(seen) : pass(seen)
        }
        let isExpensive = Double(seen.cost) > 8 * blind || seen.raises > 1
        if place > (isExpensive ? 0.97 : 0.94) { return raise(to: 3 * Double(seen.bet), seen) }
        return place > 1 - opens * (isExpensive ? 0.3 : 0.7) ? stay(seen) : pass(seen)
    }

    /// Como `enter`, contando quem ainda vai falar e o preço, e com menos respeito por quem aumenta sempre.
    private func enterMinding(_ seen: PoquerObservation, _ hand: UInt64, _ rivals: [Int]) -> PoquerRules.Move {
        let place = PoquerCombos.preflop[PoquerCombos.masks.firstIndex(of: hand)!], blind = Double(seen.bigBlind)
        let behind = rivals.count { !seen.players[$0].hasActed }
        if seen.raises == 0 {
            let limpers = seen.events.count { $0.action == .call }
            let opens = limpers > 0 ? 0.28 : [0.7, 0.9, 0.55, 0.38, 0.28, 0.21][min(5, behind)]
            if place > 1 - opens { return raise(to: (2.5 + Double(limpers)) * blind, seen) }
            return seen.cost * 2 <= seen.bigBlind && place > 0.35 ? stay(seen) : pass(seen)
        }
        let raiser = seen.events.last { $0.action == .raise }!.seat, habits = seen.players[raiser].habits, memory = skill.memory ?? 1
        let usual = (Double(habits.raised) + memory * 0.2) / (Double(habits.hands) + memory)
        let range = PoquerMath.pow(min(1, usual), 1 + 0.6 * Double(seen.raises - 1)) * (Double(seen.cost) > 8 * blind ? 0.7 : 1)
        let price = Double(seen.cost) / Double(seen.pot + seen.cost)
        if place > 1 - range * 0.45 { return raise(to: 3 * Double(seen.bet), seen) }
        return place > 1 - range * (2.2 - 3 * price) ? stay(seen) : pass(seen)
    }

    /// Depois do flop, joga a mesma coleção de mundos com cada aposta possível. Em cada um, o adversário segue se a mão dele está entre as
    /// que pagariam aquele preço, e quem segue vai até a última carta.
    private func ranges(_ seen: PoquerObservation, _ random: inout SeededGenerator) throws -> PoquerRules.Move {
        let rivals = rivals(seen), me = seen.players[seen.seat], hand = mask(seen)
        if seen.street == .preflop { return skill.minds ? enterMinding(seen, hand, rivals) : enter(seen, hand, rivals, &random) }
        let boards = [0, 3, 4, 5].filter { $0 <= seen.board.count }
        let board = seen.board.reduce(0) { $0 | $1.bit }
        let strengths = boards.map { count in
            count == 0 ? PoquerCombos.preflop
                : PoquerCombos.strengths(board: seen.board.prefix(count).reduce(0) { $0 | $1.bit }, count: count)
        }
        try Task.checkCancellation()
        let guesses = rivals.map { seat in
            PoquerRange(seat: seat, events: seen.events, strengths: strengths, known: hand | board,
                        habits: skill.memory == nil ? .init() : seen.players[seat].habits, memory: skill.memory ?? 1, bigBlind: seen.bigBlind)
        }

        // As apostas a comparar.
        var targets: Set<Int> = []
        if seen.raiseRange != nil {
            targets = Set([0.4, 0.75, 1.3].compactMap { Self.target(share($0, seen), seen) })
            // Tudo de uma vez, quando já não é muito mais que o pote.
            if Double(me.chips) < 3.5 * Double(seen.pot + seen.cost) { targets.insert(Self.target(1e9, seen)!) }
        }
        let raises = targets.sorted()
        // Em que posição a mão de cada adversário precisa estar para ele seguir.
        let cuts = raises.map { raise in
            rivals.map { cut(raise: raise, against: $0, count: rivals.count, seen) }
        }

        var stays = 0.0, gains = [Double](repeating: 0, count: raises.count), count = 0
        var masks = [UInt64](repeating: 0, count: rivals.count), places = [Double](repeating: 0, count: rivals.count)
        var ranks = [HandRank](repeating: HandRank(mask: hand), count: rivals.count)
        let pot = Double(seen.pot), cost = Double(seen.cost)
        worlds: for world in 0..<skill.worlds {
            if world % 64 == 0 { try Task.checkCancellation() }
            var used = hand | board
            for index in rivals.indices {
                var tries = 0, combo: Int
                repeat {
                    combo = guesses[index].draw(&random)
                    tries += 1
                    if tries > 20 { continue worlds }
                } while PoquerCombos.masks[combo] & used != 0
                masks[index] = PoquerCombos.masks[combo]
                places[index] = guesses[index].places[combo]
                used |= masks[index]
            }
            let final = board | PoquerCombos.draw(5 - seen.board.count, &used, &random), mine = HandRank(mask: hand | final)
            for index in rivals.indices { ranks[index] = HandRank(mask: masks[index] | final) }
            count += 1

            func share(where isIn: (Int) -> Bool) -> Double {
                var ties = 1.0
                for index in rivals.indices where isIn(index) {
                    if ranks[index] > mine { return 0 }
                    if ranks[index] == mine { ties += 1 }
                }
                return 1 / ties
            }
            stays += share { _ in true } * (pot + cost) - cost
            for (choice, raise) in raises.enumerated() {
                let paid = Double(raise - me.bet)
                var total = pot + paid, isCalled = false, most = 0.0
                for index in rivals.indices where places[index] >= cuts[choice][index] {
                    let rival = seen.players[rivals[index]], extra = Double(min(rival.chips, raise - rival.bet))
                    total += extra
                    most = max(most, extra + Double(rival.bet))
                    isCalled = true
                }
                // O que ninguém consegue pagar volta.
                let returned = isCalled ? max(0, Double(raise) - most) : 0
                gains[choice] += isCalled
                    ? share { places[$0] >= cuts[choice][$0] } * (total - returned) - (paid - returned) : pot
            }
        }
        guard count > 0 else { return pass(seen) }

        // Quem só paga ainda vai enfrentar apostas, e mais ainda se falar antes dos outros.
        let isLast = !rivals.contains { behind($0, seen) }
        let left = seen.street == .river || rivals.allSatisfy { seen.players[$0].chips == 0 } || seen.cost == me.chips ? 0.0 : 1
        let burden = left * (isLast ? 0.03 : 0.06) * (pot + cost)
        var best = (move: pass(seen), value: 0.0)
        let paying = stays / Double(count) - (seen.cost > 0 ? burden : 0)
        if seen.cost == 0 || paying > 0 { best = (stay(seen), paying) }
        for (index, raise) in raises.enumerated() {
            // Um aumento também pode ser aumentado: pede um pouco mais de certeza.
            let risk = Double(raise - me.bet), value = gains[index] / Double(count) - 0.1 * risk * (raise == me.bet + me.chips ? 1 : 1 + left)
            if value > best.value { best = (.raise(to: raise), value) }
        }
        return best.move
    }

    /// Se `seat` fala depois de quem está na vez, depois do flop.
    private func behind(_ seat: Int, _ seen: PoquerObservation) -> Bool {
        func place(_ seat: Int) -> Int { (seat - seen.button - 1 + seen.players.count) % seen.players.count }
        return place(seat) > place(seen.seat)
    }

    /// Quanto maior a aposta em relação ao pote, menos mãos pagam; e juntos, os adversários se dividem nessa conta.
    private func cut(raise: Int, against seat: Int, count: Int, _ seen: PoquerObservation) -> Double {
        let rival = seen.players[seat], price = Double(min(rival.chips, raise - rival.bet))
        guard price > 0 else { return 0 }
        let pot = Double(seen.pot) + Double(raise - seen.players[seen.seat].bet)
        var folds = PoquerMath.pow(price / pot, 1 / Double(count))
        if let memory = skill.memory {
            // Quem costuma pagar foge menos; quem foge muito não ganha crédito por isso, porque foge das mãos ruins.
            let habits = rival.habits
            folds *= min(1, (Double(habits.folds) + memory / 2) / (Double(habits.faced) + memory) / 0.5)
        }
        return min(0.9, folds)
    }
}
