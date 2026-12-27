import CardCore
import SuiteCore

/// Como um nível joga. A banca não escolhe nada: os níveis são dos outros jogadores da mesa.
@_spi(Tuning) public struct BlackjackSkill: Sendable {
    public enum Style: Sendable {
        /// Pede até um número qualquer entre 13 e 17.
        case hunch
        /// Pede até 17, dobra com 10 e 11 e divide ases e oitos.
        case habit
        /// A decisão de maior valor esperado.
        case odds
    }

    public var style: Style
    /// Chance em cem de decidir à toa.
    public var slips: Int
    /// Conta as cartas que saíram, para jogar e apostar.
    public var counts: Bool
    /// Aposta olhando o placar quando a partida está acabando.
    public var watchesScore: Bool
    /// Vezes que joga o fim da partida antes de cada decisão das últimas rodadas.
    public var simulations: Int

    public static func of(_ level: ComputerLevel) -> BlackjackSkill {
        switch level {
        case .iniciante: BlackjackSkill(style: .hunch, slips: 20, counts: false, watchesScore: false, simulations: 0)
        case .casual: BlackjackSkill(style: .habit, slips: 5, counts: false, watchesScore: false, simulations: 0)
        case .intermediario: BlackjackSkill(style: .odds, slips: 0, counts: false, watchesScore: false, simulations: 0)
        case .forte: BlackjackSkill(style: .odds, slips: 0, counts: true, watchesScore: true, simulations: 0)
        case .mestre: BlackjackSkill(style: .odds, slips: 0, counts: true, watchesScore: true, simulations: 1500)
        }
    }
}

/// Outro jogador na mesa. Só usa o que todos veem: as cartas abertas, as fichas e quais cartas já saíram do sapato.
public struct BlackjackComputer: ComputerPlayer {
    public typealias Rules = BlackjackRules
    private typealias Action = BlackjackOdds.Action

    /// Quantas rodadas antes do fim vale a pena simular o resto da partida.
    private static let endgame = 3

    private let skill: BlackjackSkill

    public init(level: ComputerLevel) { skill = .of(level) }

    @_spi(Tuning) public init(skill: BlackjackSkill) { self.skill = skill }

    public func chooseMove(
        from observation: BlackjackObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> BlackjackRules.Move {
        try Task.checkCancellation()
        switch observation.phase {
        case .over: return .nextRound
        case .bet: return .bet(try bet(observation, &random))
        case .insurance: return .insure(insures(observation, &random))
        case .play: return try play(observation, &random)
        }
    }

    private func odds(_ seen: BlackjackObservation, counting: Bool) -> BlackjackOdds {
        BlackjackOdds(options: seen.options, unseen: counting ? seen.unseen : [Card].decks(seen.options.decks))
    }

    // MARK: Apostar

    private func bet(_ seen: BlackjackObservation, _ random: inout SeededGenerator) throws -> Int {
        func limited(_ amount: Int) -> Int { max(BlackjackOptions.minBet, min(seen.maxBet, amount)) }
        guard skill.watchesScore else {
            return limited(skill.style == .odds ? 80 : 10 * (2 + random.int(below: 6)))
        }
        let edge = odds(seen, counting: skill.counts).edge()
        let table = BlackjackSimulation(seen, chart: BlackjackChart(odds(seen, counting: false)), unseen: seen.unseen)
        let plan = limited(table.planBet(for: seen.seat, edge: edge))
        guard isEndgame(seen) else { return plan }

        // Além de alguns valores redondos, os que passam por pouco cada um dos outros, ganhando ele ou não.
        let mine = seen.players[seen.seat].chips
        var amounts: Set<Int> = [10, 50, 100, 200, 300, seen.maxBet, plan]
        for (index, player) in seen.players.enumerated() where index != seen.seat && player.chips >= BlackjackOptions.minBet {
            for reach in [player.chips, player.chips + (player.bet ?? 0)] {
                amounts.insert((abs(reach - mine) + 10) / 10 * 10)
                amounts.insert((abs(reach - mine) - 1) / 10 * 10)
            }
        }
        let choices = amounts.map(limited).reduce(into: Set()) { $0.insert($1) }.sorted()
        return try best(choices, first: plan, in: table, seat: seen.seat, edge: edge, &random) { $0.seats[seen.seat].bet = $1 }
    }

    private func isEndgame(_ seen: BlackjackObservation) -> Bool {
        skill.simulations > 0 && seen.players.count > 1 && seen.options.rounds - seen.roundNumber < Self.endgame
    }

    /// A escolha que mais vezes ganha a partida, sempre com os mesmos sapatos para todas.
    private func best<Choice: Equatable>(
        _ choices: [Choice], first: Choice, in table: BlackjackSimulation, seat: Int, edge: Double,
        _ random: inout SeededGenerator, apply: (inout BlackjackSimulation, Choice) -> Void
    ) throws -> Choice {
        guard choices.count > 1 else { return choices[0] }
        var table = table
        var wins = [Double](repeating: 0, count: choices.count)
        for round in 0..<skill.simulations {
            if round % 32 == 0 { try Task.checkCancellation() }
            table.shuffle(&random)
            for (index, choice) in choices.enumerated() {
                var trial = table
                apply(&trial, choice)
                wins[index] += trial.finish(for: seat, edge: edge)
            }
        }
        let base = choices.firstIndex(of: first) ?? 0
        var best = base
        // Diferenças menores que o erro da amostra ficam com a escolha de sempre.
        let margin = 0.5 * Double(skill.simulations).squareRoot()
        for index in choices.indices where wins[index] > wins[base] + margin && wins[index] > wins[best] { best = index }
        return choices[best]
    }

    // MARK: Jogar

    private func insures(_ seen: BlackjackObservation, _ random: inout SeededGenerator) -> Bool {
        guard seen.canInsure else { return false }
        switch skill.style {
        case .hunch: return random.chance(1, in: 2)
        case .habit: return seen.players[seen.seat].hands[0].value.total >= 20
        // Paga o dobro: só vale se mais de um terço das cartas que restam valem dez.
        case .odds: return odds(seen, counting: skill.counts).chances[9] > 1.0 / 3
        }
    }

    private func play(_ seen: BlackjackObservation, _ random: inout SeededGenerator) throws -> BlackjackRules.Move {
        let hand = seen.players[seen.seat].hands[seen.handIndex], value = hand.value, up = seen.dealer[0].points
        if random.chance(skill.slips, in: 100) { return random.chance(1, in: 2) ? .hit : .stand }
        switch skill.style {
        case .hunch: return value.total < 13 + random.int(below: 5) ? .hit : .stand
        case .habit:
            if seen.canSplit, [1, 8].contains(hand.cards[0].points) { return .split }
            if seen.canDouble, (10...11).contains(value.total), !value.isSoft, up < value.total { return .double }
            return value.total < 17 ? .hit : .stand
        case .odds:
            let odds = odds(seen, counting: skill.counts)
            var table = BlackjackOdds.Table(odds, up: up)
            let action = table.choose(
                value, pair: seen.canSplit ? hand.cards[0].points : nil, canDouble: seen.canDouble, canSurrender: seen.canSurrender).action
            guard isEndgame(seen) else { return move(action) }
            let actions: [Action] = [.stand, .hit] + (seen.canDouble ? [.double] : []) + (seen.canSplit ? [.split] : [])
                + (seen.canSurrender ? [.surrender] : [])
            let end = BlackjackSimulation(seen, chart: BlackjackChart(self.odds(seen, counting: false)), unseen: seen.unseen)
            return move(try best(actions, first: action, in: end, seat: seen.seat, edge: 0, &random) {
                $0.act($1, on: seen.handIndex, of: seen.seat)
            })
        }
    }

    private func move(_ action: Action) -> BlackjackRules.Move {
        switch action {
        case .stand: .stand
        case .hit: .hit
        case .double: .double
        case .split: .split
        case .surrender: .surrender
        }
    }
}

extension BlackjackObservation {
    /// O que ainda pode sair: o sapato e a carta fechada, sem ordem.
    var unseen: [Card] {
        let seen = Set(discards + dealer + players.flatMap { $0.hands.flatMap(\.cards) })
        return [Card].decks(options.decks).filter { !seen.contains($0) }
    }
}
