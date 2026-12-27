import Darwin
import SuiteCore

/// O que cada nível muda no gamão. Os cinco conhecem a mesma avaliação; os mais fracos erram a conta.
struct GamaoSkill {
    /// Desvio do erro na avaliação de cada jogada, em pontos.
    var noise: Float
    /// Quantas das melhores jogadas examina contra os 21 lançamentos do adversário. Zero não examina nenhuma.
    var candidates: Int
    /// Só considera jogadas que pareciam até este tanto piores que a melhor.
    var window: Float

    static func of(_ level: ComputerLevel) -> GamaoSkill {
        switch level {
        case .iniciante: GamaoSkill(noise: 0.75, candidates: 0, window: 0)
        case .casual: GamaoSkill(noise: 0.36, candidates: 0, window: 0)
        case .intermediario: GamaoSkill(noise: 0.18, candidates: 0, window: 0)
        case .forte: GamaoSkill(noise: 0.07, candidates: 0, window: 0)
        case .mestre: GamaoSkill(noise: 0, candidates: 8, window: 0.16)
        }
    }
}

/// Adversário do gamão. Só vê a mesa: os próximos dados são sorteados pelas regras, longe dele.
public struct GamaoComputer: ComputerPlayer {
    public typealias Rules = GamaoRules

    public let level: ComputerLevel
    var skill: GamaoSkill
    let net: GamaoNet

    public init(level: ComputerLevel) { self.init(level: level, net: .trained) }

    init(level: ComputerLevel, net: GamaoNet) {
        self.level = level
        self.net = net
        skill = .of(level)
    }

    public func chooseMove(
        from table: GamaoObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> GamaoRules.Move {
        try Task.checkCancellation()
        let me = GamaoPlayer(seat: seat) ?? .dark
        let duel = table.board.duel(for: me)
        switch table.phase {
        case .between:
            return .nextGame
        case .rolling:
            return table.canDouble && shouldDouble(table, duel, me, random: &random) ? .double : .roll
        case .doubled:
            // Quem dobrou está para rolar.
            let equity = -estimate(duel.flipped, random: &random).equity(countsGammons: table.scoring.countsGammons)
            return equity >= takeLimit(table, me) ? .accept : .decline
        case .moving:
            let plays = duel.plays(table.remaining)
            guard !plays.isEmpty else { return .endTurn }
            return .step(try best(plays, table, me, random: &random))
        }
    }

    // MARK: Peças

    /// Pontos que cada resultado vale nesta partida: ganhar além do necessário não ajuda.
    private func value(_ estimate: GamaoNet.Estimate, _ table: GamaoObservation, _ me: GamaoPlayer) -> Float {
        guard table.scoring.countsGammons else { return 2 * estimate.win - 1 }
        let needsMine = table.score[me.seat.index] + table.cube < table.scoring.target
        let needsTheirs = table.score[me.opposite.seat.index] + table.cube < table.scoring.target
        return 2 * estimate.win - 1 + (needsMine ? estimate.winGammon : 0) - (needsTheirs ? estimate.loseGammon : 0)
    }

    /// Quanto vale para mim uma posição em que o adversário vai rolar.
    private func valueAfterMyPlay(_ duel: GamaoDuel, _ table: GamaoObservation, _ me: GamaoPlayer) -> Float {
        -value(net.estimate(duel.flipped), table, me.opposite)
    }

    private func best(
        _ plays: [(result: GamaoDuel, first: GamaoStep)], _ table: GamaoObservation, _ me: GamaoPlayer,
        random: inout SeededGenerator
    ) throws -> GamaoStep {
        // Jogadas que acabam com a partida não passam pelo sorteio do erro.
        if let winning = plays.first(where: { $0.result.winPoints > 0 }) { return winning.first }
        guard plays.count > 1 else { return plays[0].first }
        var scored = plays.map { play in
            (play: play, value: valueAfterMyPlay(play.result, table, me) + noise(&random))
        }
        scored.sort { $0.value > $1.value }
        guard skill.candidates > 1 else { return scored[0].play.first }

        let close = scored.prefix(skill.candidates).filter { $0.value >= scored[0].value - skill.window }
        guard close.count > 1 else { return scored[0].play.first }
        var top = (value: -Float.infinity, step: scored[0].play.first)
        for candidate in close {
            try Task.checkCancellation()
            let value = valueAfterReply(candidate.play.result.flipped, table, me)
            if value > top.value { top = (value, candidate.play.first) }
        }
        return top.step
    }

    /// Média, sobre os 21 lançamentos, da melhor resposta do adversário. `duel.mine` são as peças dele.
    private func valueAfterReply(_ duel: GamaoDuel, _ table: GamaoObservation, _ me: GamaoPlayer) -> Float {
        var total: Float = 0
        for high in 1...6 {
            for low in 1...high {
                let plays = duel.plays(high == low ? [high, high, high, high] : [high, low])
                let reply = plays.map { valueAfterMyPlay($0.result, table, me.opposite) }.max()
                    ?? valueAfterMyPlay(duel, table, me.opposite)
                total -= reply * (high == low ? 1 : 2)
            }
        }
        return total / 36
    }

    /// Erro de avaliação de quem ainda está aprendendo: soma de sorteios, parecida com uma curva normal.
    private func noise(_ random: inout SeededGenerator) -> Float {
        guard skill.noise > 0 else { return 0 }
        let sum = (0..<6).reduce(0) { sum, _ in sum + random.int(below: 2001) - 1000 }
        return Float(sum) / 1000 / 1.414 * skill.noise
    }

    private func estimate(_ duel: GamaoDuel, random: inout SeededGenerator) -> GamaoNet.Estimate {
        var estimate = net.estimate(duel)
        estimate.win = min(1, max(0, estimate.win + noise(&random) / 3))
        return estimate
    }

    // MARK: Dado de dobrar

    /// Recusar perde o valor atual do dado, então aceitar compensa se a perda esperada com o dobro não for maior.
    /// Quem aceita fica com o dado, o que vale um pouco mais.
    private func takeLimit(_ table: GamaoObservation, _ me: GamaoPlayer) -> Float {
        let theirs = table.score[me.opposite.seat.index]
        // Se recusar já entrega a partida, aceitar nunca é pior.
        return theirs + table.cube >= table.scoring.target ? -.infinity : -0.56
    }

    private func shouldDouble(
        _ table: GamaoObservation, _ duel: GamaoDuel, _ me: GamaoPlayer, random: inout SeededGenerator
    ) -> Bool {
        let (mine, theirs) = (table.score[me.seat.index], table.score[me.opposite.seat.index])
        let chances = estimate(duel, random: &random)
        // Se perder este jogo já perde a partida, o dobro não arrisca nada a mais.
        if theirs + table.cube >= table.scoring.target { return chances.win > 0.02 }
        // Muito na frente e com chance de gammon, vale mais jogar até o fim do que o adversário desistir.
        if table.scoring.countsGammons, chances.equity(countsGammons: true) > 1.02,
           mine + table.cube < table.scoring.target { return false }
        return chances.win > 0.7
    }
}
