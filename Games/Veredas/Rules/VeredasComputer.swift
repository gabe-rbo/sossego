import SuiteCore

/// O adversário. Avalia cada jogada pelo placar que espera no fim; o nível mais alto também sorteia as próximas
/// peças e joga pelos outros até voltar a sua vez.
public struct VeredasComputer: ComputerPlayer {
    public typealias Rules = VeredasRules

    private let skill: VeredasSkill

    public init(level: ComputerLevel) { skill = .of(level) }
    @_spi(Tuning) public init(skill: VeredasSkill) { self.skill = skill }

    public func chooseMove(
        from observation: VeredasRules.Observation, seat: Seat, random: inout SeededGenerator
    ) throws -> VeredasMove {
        let table = observation.table, player = seat.index
        let evaluator = VeredasEvaluator(
            skill: skill, options: table.options, remaining: observation.remainingByKind)
        var ranked = try rank(on: table, kind: observation.current, player: player, evaluator)
        guard !ranked.isEmpty else { throw CancellationError() }
        if skill.noise > 0 {
            for index in ranked.indices {
                // Soma de dois uniformes: erros pequenos são mais comuns.
                let error = Double(random.int(below: 1001) + random.int(below: 1001)) / 1000 - 1
                ranked[index].worth += error * skill.noise
            }
        }
        ranked.sort { $0.worth > $1.worth }
        guard skill.candidates > 1, observation.remainingByKind.contains(where: { $0 > 0 }) else { return ranked[0].move }
        return try lookAhead(Array(ranked.prefix(skill.candidates)), observation, player, evaluator, &random)
    }

    private struct Choice {
        var move: VeredasMove
        var table: VeredasTable
        var worth: Double
    }

    private func rank(
        on table: VeredasTable, kind: Int, player: Int, _ evaluator: VeredasEvaluator
    ) throws -> [Choice] {
        var choices: [Choice] = []
        for (point, rotations) in table.land.places(for: kind) {
            try Task.checkCancellation()
            for rotation in rotations {
                func consider(_ claim: Int?, _ flight: VeredasMove.Flight? = nil) {
                    if let claim, !skill.usesMeadows, Tile.all[kind].segments[claim].landmark == .meadow { return }
                    let move = VeredasMove(point, rotation: rotation, claim: claim, flight: flight)
                    var next = table
                    guard next.play(kind, move, by: player) else { return }
                    choices.append(Choice(move: move, table: next, worth: evaluator.advantage(of: player, on: next)))
                }
                consider(nil)
                if table.flags[player] > 0 { Tile.all[kind].segments.indices.forEach { consider($0) } }
                if table.hasBirdInHand(player) {
                    if let nook = Tile.all[kind].nook { consider(nook, .lands) }
                } else if table.options.hasHummingbird {
                    consider(nil, .returns)
                }
            }
        }
        return choices
    }

    /// Joga uma volta inteira a partir de cada candidata, com as mesmas peças sorteadas para todas.
    private func lookAhead(
        _ choices: [Choice], _ observation: VeredasRules.Observation, _ player: Int,
        _ evaluator: VeredasEvaluator, _ random: inout SeededGenerator
    ) throws -> VeredasMove {
        let players = observation.table.options.players
        var totals = [Double](repeating: 0, count: choices.count)
        for _ in 0..<skill.samples {
            var counts = observation.remainingByKind
            var drawn: [Int] = []
            for _ in 0..<players {
                // O rio sai antes do resto, e a lagoa por último.
                guard let phase = counts.indices.lazy.filter({ counts[$0] > 0 }).map({ Tile.all[$0].phase.rawValue }).min()
                else { break }
                let kinds = counts.indices.filter { counts[$0] > 0 && Tile.all[$0].phase.rawValue == phase }
                var pick = random.int(below: kinds.reduce(0) { $0 + counts[$1] })
                let kind = kinds.first { kind in
                    pick -= counts[kind]
                    return pick < 0
                }!
                counts[kind] -= 1
                drawn.append(kind)
            }
            for (index, choice) in choices.enumerated() {
                var table = choice.table
                for (step, kind) in drawn.enumerated() {
                    let next = (player + 1 + step) % players
                    let replies = try rank(on: table, kind: kind, player: next, evaluator)
                    if let best = replies.max(by: { $0.worth < $1.worth }) { table = best.table }
                }
                totals[index] += evaluator.advantage(of: player, on: table)
            }
        }
        return choices[totals.indices.max { totals[$0] < totals[$1] }!].move
    }
}
