import CardCore
import Foundation
import SuiteCore

/// Como um nível joga. Todos veem o mesmo; mudam o quanto calculam, o que deduzem e como blefam.
@_spi(Tuning) public struct TrucoSkill: Sendable {
    /// Distribuições sorteadas por decisão.
    public var worlds: Int
    /// Distribuições que imagina na cabeça de cada adversário. Zero: não pensa no que o outro pensa.
    public var depth: Int
    /// Erro, em chance de ganhar, no que acha da própria mão.
    public var noise: Double
    /// De 0 a 1, quanto acredita em um pedido de truco.
    public var belief: Double
    /// Pesa os pontos pelo placar da partida.
    public var knowsScore: Bool
    /// Ajusta-se a quem corre demais, aceita demais ou truca demais.
    public var adapts: Bool
    /// Para quem não calcula o blefe: chance em cem de trucar sem carta.
    public var idleBluff: Int
    /// Quão imprevisível é nas decisões apertadas, em chance de ganhar a partida.
    public var temperature: Double
    /// Chance de ganhar em que o outro lado fica dividido entre aceitar e correr.
    public var foldCenter = 0.33
    /// Chance de ganhar a partir da qual um pedido tem base.
    public var raiseCenter = 0.62
    /// Parte dos pedidos que supõe serem blefe quando não conhece o outro.
    public var bluffGuess = 0.05
    /// Quantas mãos de observação valem tanto quanto a suposição inicial sobre o outro lado.
    public var patience = 40.0

    /// Quanto custa dar ao outro lado o direito de aumentar, em chance de ganhar a partida.
    public var exposure = 0.06

    public init(worlds: Int, depth: Int, noise: Double, belief: Double, knowsScore: Bool, adapts: Bool,
                idleBluff: Int, temperature: Double) {
        self.worlds = worlds
        self.depth = depth
        self.noise = noise
        self.belief = belief
        self.knowsScore = knowsScore
        self.adapts = adapts
        self.idleBluff = idleBluff
        self.temperature = temperature
    }

    public static func of(_ level: ComputerLevel) -> TrucoSkill {
        switch level {
        case .iniciante:
            TrucoSkill(worlds: 4, depth: 0, noise: 0.34, belief: 0, knowsScore: false, adapts: false,
                       idleBluff: 3, temperature: 0.02)
        case .casual:
            TrucoSkill(worlds: 10, depth: 0, noise: 0.2, belief: 0, knowsScore: false, adapts: false,
                       idleBluff: 5, temperature: 0.02)
        case .intermediario:
            TrucoSkill(worlds: 24, depth: 0, noise: 0.1, belief: 0, knowsScore: true, adapts: false,
                       idleBluff: 7, temperature: 0.015)
        case .forte:
            TrucoSkill(worlds: 48, depth: 8, noise: 0.05, belief: 0.6, knowsScore: true, adapts: false,
                       idleBluff: 0, temperature: 0.012)
        case .mestre:
            TrucoSkill(worlds: 120, depth: 16, noise: 0, belief: 1, knowsScore: true, adapts: true,
                       idleBluff: 0, temperature: 0.008)
        }
    }
}

/// Adversário e parceiro do truco. Só usa o que o lugar dele vê.
///
/// A força da mão vem de sortear o que está escondido e resolver cada distribuição. A aposta compara, em
/// chance de ganhar a partida, seguir como está, pedir aumento, aceitar e correr. O blefe sai daí: pedir com
/// carta fraca compensa quando o outro lado corre com frequência suficiente, e uma dose de acaso nas
/// decisões apertadas impede que o pedido denuncie a mão.
public struct TrucoComputer: ComputerPlayer {
    public typealias Rules = TrucoRules

    private let skill: TrucoSkill

    public init(level: ComputerLevel) { skill = .of(level) }

    @_spi(Tuning) public init(skill: TrucoSkill) { self.skill = skill }

    public func chooseMove(
        from observation: TrucoObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> TrucoRules.Move {
        try Task.checkCancellation()
        if observation.phase == .over { return .nextHand }
        // Às cegas não há o que escolher.
        guard observation.hand != nil else { return .play(0) }
        var table = TrucoTable(observation, skill: skill)
        try table.imagine(skill.worlds, random: &random)
        switch observation.phase {
        case .special: return decideSpecial(table, &random)
        case .answer: return try decideAnswer(&table, &random)
        default: return try decidePlay(&table, &random)
        }
    }

    // MARK: Sorteios

    private func error(_ random: inout SeededGenerator) -> Double {
        guard skill.noise > 0 else { return 0 }
        // Soma de dois uniformes: erros pequenos são mais comuns.
        return (Double(random.int(below: 1001) + random.int(below: 1001)) / 1000 - 1) * skill.noise
    }

    /// Escolhe quase sempre a melhor; perto do empate, qualquer uma das duas.
    private func prefers(_ a: Double, over b: Double, _ random: inout SeededGenerator) -> Bool {
        let chance = 1 / (1 + exp((b - a) / skill.temperature))
        return Double(random.int(below: 10_000)) < chance * 10_000
    }

    // MARK: Decisões

    private func decideSpecial(_ table: TrucoTable, _ random: inout SeededGenerator) -> TrucoRules.Move {
        let odds = table.odds().shifted(by: error(&random))
        let values = table.options.ladder.values
        return prefers(table.worth(odds, stake: values[1]), over: table.worth(points: -values[0]), &random)
            ? .accept : .run
    }

    private func decideAnswer(_ table: inout TrucoTable, _ random: inout SeededGenerator) throws -> TrucoRules.Move {
        let values = table.options.ladder.values
        let step = table.observation.step
        try table.believeRaise()
        let odds = table.odds().shifted(by: error(&random))
        let accept = table.worth(odds, stake: values[step + 1])
        let run = table.worth(points: -values[step])
        if table.observation.canRaise {
            let raise = try raiseWorth(&table, odds: odds, from: step + 1, &random)
            if raise > max(accept, run), prefers(raise, over: max(accept, run), &random) { return .raise }
        }
        return prefers(accept, over: run, &random) ? .accept : .run
    }

    private func decidePlay(_ table: inout TrucoTable, _ random: inout SeededGenerator) throws -> TrucoRules.Move {
        table.believePast()
        let choices = table.moveOdds()
        var best = 0, bestWorth = -Double.infinity
        let stake = table.options.ladder.values[table.observation.step]
        for (index, choice) in choices.enumerated() {
            // Valendo o mesmo, guarda a carta mais forte.
            let worth = table.worth(choice.odds.shifted(by: error(&random)), stake: stake)
                - Double(choice.strength) * 0.0001
            if worth > bestWorth { (best, bestWorth) = (index, worth) }
        }
        let choice = choices[best]
        if table.observation.canRaise {
            let odds = choice.odds.shifted(by: error(&random))
            let raise = try raiseWorth(&table, odds: odds, from: table.observation.step, &random)
            if prefers(raise, over: table.worth(odds, stake: stake), &random) { return .raise }
        }
        // Uma carta que já perdeu a vaza não precisa contar nada a ninguém.
        let covers = skill.depth > 0 && table.observation.canCover && table.losesTrick(choice.strength)
            && random.chance(1, in: 2)
        return .play(choice.index, covered: covers)
    }

    /// Quanto vale pedir o próximo degrau.
    private func raiseWorth(
        _ table: inout TrucoTable, odds: TrucoOdds, from step: Int, _ random: inout SeededGenerator
    ) throws -> Double {
        let values = table.options.ladder.values
        if skill.depth == 0 {
            // Sem pensar no outro: pede com carta boa e, de vez em quando, sem nenhuma.
            if random.chance(skill.idleBluff, in: 100) { return 2 }
            return odds.win > (step == 0 ? 0.68 : 0.8) ? 2 : -1
        }
        let answer = try table.answerToRaise(shift: odds.win - table.odds().win)
        let folded = table.worth(points: values[step])
        let called = table.worth(answer.oddsIfCalled, stake: values[step + 1])
        // O pedido passa ao outro lado o direito de aumentar de novo.
        let risk = step + 2 < values.count ? skill.exposure : 0
        return answer.folds * folded + (1 - answer.folds) * (called - risk)
    }
}

/// Chance de ganhar e de empatar a mão; o resto é derrota.
struct TrucoOdds {
    var win: Double
    var tie: Double

    func shifted(by amount: Double) -> TrucoOdds {
        guard amount != 0 else { return self }
        let win = min(1, max(0, win + amount))
        return TrucoOdds(win: win, tie: min(tie, 1 - win))
    }
}

/// A mesa como um lugar a imagina: distribuições possíveis, cada uma com um peso.
struct TrucoTable {
    let observation: TrucoObservation
    let options: TrucoOptions
    private let skill: TrucoSkill
    private let equity: TrucoEquity
    private let solver: TrucoSolver
    private let me: Int
    private let team: Int
    /// Posição sem as mãos dos outros.
    private var base = TrucoSolver.Position()
    /// Forças das cartas que este lugar não viu.
    private var hidden: [Int]
    /// Forças das cartas que ninguém mostrou: as escondidas e as minhas.
    private let publicHidden: [Int]
    private let hand: [Int]
    private var worlds: [(position: TrucoSolver.Position, weight: Double)] = []
    /// O que cada mão adversária acharia da própria chance.
    private var perceived: [UInt64: Double] = [:]

    init(_ observation: TrucoObservation, skill: TrucoSkill) {
        self.observation = observation
        self.skill = skill
        options = observation.options
        equity = .of(options)
        solver = TrucoSolver(options: options, starter: observation.starter)
        me = observation.seat
        team = options.team(of: me)
        let (options, vira) = (options, observation.vira)
        func strength(_ card: Card) -> Int { options.strength(card, vira: vira) }
        let seen = Set(observation.seen)
        hidden = options.cards.filter { !seen.contains($0) }.map(strength)
        hand = (observation.hand ?? []).map(strength)
        publicHidden = hidden + hand

        for trick in observation.tricks {
            var current = TrucoSolver.Position()
            for play in trick.plays { TrucoSolver.add(play.card.map(strength).flatMap { play.isCovered ? -1 : $0 } ?? -1, seat: play.seat, to: &current) }
            if trick.plays.count == options.seatCount {
                let owner = current.topTeams == 3 ? 2 : current.topTeams - 1
                if base.firstTrick < 0 { base.firstTrick = owner } else { base.secondTrick = owner }
            } else {
                (base.played, base.top, base.topTeams) = (current.played, current.top, current.topTeams)
                (base.firstBest, base.lastBest, base.opener) = (current.firstBest, current.lastBest, trick.leader)
            }
        }
        base.turn = observation.turn
        base.setHand(me, hand)
        if let partner = observation.partnerHand { base.setHand((me + 2) % 4, partner.map(strength)) }
    }

    // MARK: Distribuições

    private var isPartnerKnown: Bool { observation.partnerHand != nil }

    mutating func imagine(_ count: Int, random: inout SeededGenerator) throws {
        worlds.reserveCapacity(count)
        for index in 0..<count {
            if index % 16 == 0 { try Task.checkCancellation() }
            var position = base
            var drawn = 0
            for seat in 0..<options.seatCount where seat != me && !(isPartnerKnown && seat == (me + 2) % 4) {
                for slot in 0..<observation.handCounts[seat] {
                    hidden.swapAt(drawn, drawn + random.int(below: hidden.count - drawn))
                    position.hands |= UInt64(hidden[drawn] + 1) << UInt64(seat * 15 + slot * 5)
                    drawn += 1
                }
            }
            worlds.append((position, 1))
        }
    }

    /// Média do resultado das distribuições sorteadas.
    func odds() -> TrucoOdds {
        odds { $0.turn == me && observation.phase == .play ? solver.value($0) : solver.value($0) }
    }

    private func odds(_ value: (TrucoSolver.Position) -> Int) -> TrucoOdds {
        var (win, tie, total) = (0.0, 0.0, 0.0)
        for world in worlds where world.weight > 0 {
            let result = value(world.position) * (team == 0 ? 1 : -1)
            if result > 0 { win += world.weight } else if result == 0 { tie += world.weight }
            total += world.weight
        }
        return total == 0 ? TrucoOdds(win: 0.5, tie: 0) : TrucoOdds(win: win / total, tie: tie / total)
    }

    /// Cada carta diferente da mão, com a chance de ganhar jogando-a.
    func moveOdds() -> [(index: Int, strength: Int, odds: TrucoOdds)] {
        var seen = Set<Int>()
        return hand.enumerated().compactMap { slot, strength in
            guard seen.insert(strength).inserted else { return nil }
            return (slot, strength, odds { solver.after($0, slot: slot, strength: strength) })
        }
    }

    /// A carta já não pode ganhar esta vaza.
    func losesTrick(_ strength: Int) -> Bool { base.played > 0 && strength < base.top }

    // MARK: Valor

    /// Chance de ganhar a partida se o placar mudar por estes pontos, a favor ou contra.
    func worth(points: Int) -> Double {
        let (mine, theirs) = (observation.scores[team], observation.scores[1 - team])
        if skill.knowsScore { return points >= 0 ? equity[mine + points, theirs] : equity[mine, theirs - points] }
        return 0.5 + Double(points) / 24
    }

    func worth(_ odds: TrucoOdds, stake: Int) -> Double {
        let tieWorth = options.allTied == .nobody ? worth(points: 0) : 0
        return odds.win * worth(points: stake) + odds.tie * tieWorth
            + (1 - odds.win - odds.tie) * worth(points: -stake)
    }

    // MARK: O que o outro pensa

    /// A chance de ganhar na visão de outro lugar, que não conhece a minha mão.
    private mutating func perception(of seat: Int, in position: TrucoSolver.Position) -> Double {
        let count = observation.handCounts[seat]
        let cards = (0..<3).map { position.strength(seat: seat, slot: $0) }.filter { $0 >= 0 }.sorted()
        let key = cards.reduce(UInt64(seat)) { $0 << 5 | UInt64($1 + 1) }
        if let known = perceived[key] { return known }
        var others = publicHidden
        for card in cards { if let index = others.firstIndex(of: card) { others.swapAt(index, others.count - 1); others.removeLast() } }
        // O sorteio depende só da mão imaginada: a mesma mão pensa sempre igual.
        var random = SeededGenerator(seed: key &* 0x9E37_79B9_7F4A_7C15)
        var total = 0.0
        for _ in 0..<skill.depth {
            var imagined = base
            imagined.hands = 0
            imagined.setHand(seat, cards)
            var drawn = 0
            for other in 0..<options.seatCount where other != seat {
                for slot in 0..<observation.handCounts[other] {
                    others.swapAt(drawn, drawn + random.int(below: others.count - drawn))
                    imagined.hands |= UInt64(others[drawn] + 1) << UInt64(other * 15 + slot * 5)
                    drawn += 1
                }
            }
            total += Double(solver.value(imagined) * (seat % 2 == 0 ? 1 : -1) + 1) / 2
        }
        let result = count == 0 ? 0.5 : total / Double(skill.depth)
        perceived[key] = result
        return result
    }

    private static func rise(_ x: Double, around center: Double, width: Double) -> Double {
        1 / (1 + exp((center - x) / width))
    }

    /// Quanto blefa o lado que pediu: a parte dos pedidos que as cartas boas não explicam.
    private var bluffRate: Double {
        guard skill.adapts else { return skill.bluffGuess }
        let habits = observation.habits[1 - team]
        // Começa supondo um jogador comum e aprende com a partida.
        let frequency = (skill.patience / 3 + Double(habits.raisedHands)) / (skill.patience + Double(habits.hands))
        return min(0.95, max(0.04, skill.bluffGuess + (frequency - 1 / 3) * 1.3))
    }

    /// Dá mais peso às distribuições em que o pedido que acabou de ser feito tem base.
    mutating func believeRaise() throws {
        guard skill.belief > 0, let caller = observation.calls.last?.seat else { return }
        let bluff = bluffRate
        for index in worlds.indices {
            if index % 16 == 0 { try Task.checkCancellation() }
            let chance = perception(of: caller, in: worlds[index].position)
            let likely = bluff + (1 - bluff) * Self.rise(chance, around: skill.raiseCenter, width: 0.07)
            worlds[index].weight *= 1 - skill.belief + skill.belief * likely
        }
    }

    /// Quem já pediu ou aceitou aumento nesta mão deve ter guardado alguma coisa.
    mutating func believePast() {
        guard skill.belief > 0 else { return }
        for call in observation.calls where call.seat != me && call.step > 0 && call.kind != .run {
            guard !(isPartnerKnown && call.seat % 2 == team), observation.handCounts[call.seat] > 0 else { continue }
            for index in worlds.indices {
                let best = (0..<3).map { worlds[index].position.strength(seat: call.seat, slot: $0) }.max()!
                // O três e meio conta como um três, e cada manilha, um degrau a mais.
                let promise = best > TrucoOptions.jokerStrength ? best - 7 : max(0, min(best, 9) - 6)
                worlds[index].weight *= 1 + skill.belief * Double(promise) * 0.12
            }
        }
    }

    /// O que acontece se eu pedir aumento agora: com que chance correm, e a minha mão contra quem fica.
    mutating func answerToRaise(shift: Double) throws -> (folds: Double, oddsIfCalled: TrucoOdds) {
        // Quem responde é o próximo do outro lado, ou o lugar 0, que fala sempre pelo dele.
        let answering = team == 1 ? 0 : (me + 1) % options.seatCount
        var folds: [Double] = []
        folds.reserveCapacity(worlds.count)
        var (folded, total) = (0.0, 0.0)
        for index in worlds.indices {
            if index % 16 == 0 { try Task.checkCancellation() }
            let chance = perception(of: answering, in: worlds[index].position)
            // O outro desconfia do pedido, então só fica com um pouco mais do que a conta seca pede.
            folds.append(1 - Self.rise(chance, around: skill.foldCenter, width: 0.07))
            folded += folds[index] * worlds[index].weight
            total += worlds[index].weight
        }
        var rate = total == 0 ? 0.4 : folded / total
        if skill.adapts, rate > 0.001, rate < 0.999 {
            let habits = observation.habits[1 - team]
            let learned = (rate * skill.patience + Double(habits.ran)) / (skill.patience + Double(habits.faced))
            for index in folds.indices {
                folds[index] = learned < rate ? folds[index] * learned / rate
                    : 1 - (1 - folds[index]) * (1 - learned) / (1 - rate)
            }
            rate = learned
        }
        let kept = worlds
        for index in worlds.indices { worlds[index].weight *= 1 - folds[index] }
        let called = odds().shifted(by: shift)
        worlds = kept
        return (rate, called)
    }
}
