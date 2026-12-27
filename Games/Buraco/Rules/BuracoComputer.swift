import CardCore
import SuiteCore

@_spi(Tuning) extension BuracoSkill {
    public static func of(_ level: ComputerLevel) -> BuracoSkill {
        switch level {
        case .iniciante: BuracoSkill(remembers: false, caution: 0, foresight: 0.15, noise: 150, beam: 1, draws: 1)
        case .casual: BuracoSkill(remembers: false, caution: 0, foresight: 0.4, noise: 100, beam: 1, draws: 2)
        case .intermediario: BuracoSkill(remembers: false, caution: 0, foresight: 0.6, noise: 62, beam: 1, draws: 3)
        case .forte: BuracoSkill(remembers: false, caution: 0.3, foresight: 0.75, noise: 46, beam: 2, draws: 4)
        case .mestre: BuracoSkill(remembers: true, caution: 0.5, foresight: 1, noise: 0, beam: 4, draws: 8)
        }
    }
}

/// Adversário e parceiro do buraco. Decide uma jogada por vez, só com o que o lugar dele viu.
public struct BuracoComputer: ComputerPlayer {
    public typealias Rules = BuracoRules

    public let level: ComputerLevel
    private let skill: BuracoSkill

    @_spi(Tuning) public init(skill: BuracoSkill) {
        level = .mestre
        self.skill = skill
    }

    public init(level: ComputerLevel) {
        self.level = level
        skill = .of(level)
    }

    public func chooseMove(
        from observation: BuracoObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> BuracoRules.Move {
        try Task.checkCancellation()
        if observation.phase == .over { return .nextHand }
        let judge = BuracoJudge(observation, skill: skill)
        // O que está escondido é sorteado; a avaliação não olha para essas cartas.
        let state = BuracoRules.State(imagining: observation, random: &random)
        switch observation.phase {
        case .play: return plan(state, judge, &random).move
        default: return try chooseSource(state, observation, judge, &random)
        }
    }

    /// Monte ou lixo: compara levar o lixo com a média de algumas compras possíveis.
    private func chooseSource(
        _ state: BuracoRules.State, _ observation: BuracoObservation, _ judge: BuracoJudge,
        _ random: inout SeededGenerator
    ) throws -> BuracoRules.Move {
        let takes = BuracoRules.pileMoves(in: state)
        guard !takes.isEmpty else { return .draw }
        var drawing = 0.0
        for _ in 0..<skill.draws {
            try Task.checkCancellation()
            let imagined = BuracoRules.State(imagining: observation, random: &random)
            drawing += plan(BuracoRules.applying(.draw, to: imagined)!, judge, &random, beam: 1).value
        }
        var best = (move: BuracoRules.Move.draw, value: drawing / Double(skill.draws) + judge.weights.draw + jitter(&random))
        for move in takes {
            guard let next = BuracoRules.applying(move, to: state) else { continue }
            let ended = next.phase == .over || next.tookMorto != state.tookMorto
            let value: Double
            if ended {
                value = judge.stand(next, tookMortoNow: next.phase != .over).value
            } else {
                let turn = plan(next, judge, &random)
                // Trocar uma carta só por outra, sem baixar nada, poderia se repetir para sempre.
                if state.options.pile == .open, state.pile.count == 1, case .discard = turn.move { continue }
                value = turn.value
            }
            if value + jitter(&random) > best.value { best = (move, value) }
        }
        return best.move
    }

    private func jitter(_ random: inout SeededGenerator) -> Double {
        skill.noise == 0 ? 0 : (Double(random.int(below: 2001)) / 1000 - 1) * skill.noise
    }

    /// A melhor forma de terminar a vez: que jogos baixar, em que ordem, e o que descartar.
    private func plan(
        _ start: BuracoRules.State, _ judge: BuracoJudge, _ random: inout SeededGenerator, beam: Int? = nil
    ) -> (move: BuracoRules.Move, value: Double) {
        struct Line {
            var state: BuracoRules.State
            var first: BuracoRules.Move?
            var value: Double
        }
        func line(_ state: BuracoRules.State, _ first: BuracoRules.Move?) -> (Line, BuracoRules.Move?) {
            let result = judge.stand(state, tookMortoNow: state.tookMorto != start.tookMorto)
            return (Line(state: state, first: first, value: result.value + jitter(&random)),
                    first ?? result.discard.map(BuracoRules.Move.discard))
        }
        let (root, discard) = line(start, nil)
        var best = (move: discard!, value: root.value)
        var frontier = [root]
        var visited = Set<[Int]>()
        for _ in 0..<10 {
            var children: [Line] = []
            for parent in frontier {
                for move in BuracoRules.layMoves(in: parent.state) {
                    guard let next = BuracoRules.applying(move, to: parent.state),
                          visited.insert(Self.signature(next)).inserted else { continue }
                    let (child, first) = line(next, parent.first ?? move)
                    if child.value > best.value { best = (first!, child.value) }
                    if next.phase == .play, next.tookMorto == start.tookMorto { children.append(child) }
                }
            }
            if children.isEmpty { break }
            // `sort` é estável, então empates não dependem da execução.
            children.sort { $0.value > $1.value }
            frontier = Array(children.prefix(beam ?? skill.beam))
        }
        return best
    }

    /// Mesma divisão das cartas da vez, seja qual for a ordem em que foram baixadas.
    private static func signature(_ state: BuracoRules.State) -> [Int] {
        state.hands[state.turn].map(\.id).sorted() + [-1] + state.melds[state.team].map { meld in
            meld.cards.reduce(meld.cards.count) { $0 &* 131 &+ $1.id }
        }.sorted()
    }
}
