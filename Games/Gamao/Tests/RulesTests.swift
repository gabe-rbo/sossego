@testable import GamaoRules
import SuiteCore
import SuiteTestSupport
import Testing

/// Regras escritas de novo, da forma mais direta: lista todas as sequências e só depois escolhe as que valem.
private struct NaiveTable {
    /// Peças por casa de cada lado, contadas do ponto de vista dele.
    var mine: [Int]
    var theirs: [Int]

    init(_ duel: GamaoDuel) {
        mine = (0...25).map { Int(duel.mine[$0]) }
        theirs = (0...25).map { Int(duel.theirs[$0]) }
    }

    func moving(_ from: Int, _ die: Int) -> NaiveTable? {
        guard mine[from] > 0 else { return nil }
        if mine[25] > 0, from != 25 { return nil }
        var next = self
        next.mine[from] -= 1
        if from > die {
            let other = 25 - (from - die)
            if theirs[other] >= 2 { return nil }
            if theirs[other] == 1 {
                next.theirs[other] = 0
                next.theirs[25] += 1
            }
            next.mine[from - die] += 1
        } else {
            guard mine[7...25].allSatisfy({ $0 == 0 }) else { return nil }
            if from < die, from < 6, mine[(from + 1)...6].contains(where: { $0 > 0 }) { return nil }
            next.mine[0] += 1
        }
        return next
    }

    /// Todas as sequências possíveis, inclusive as incompletas.
    func sequences(_ dice: [Int]) -> [(steps: [GamaoStep], end: [Int])] {
        var all: [(steps: [GamaoStep], end: [Int])] = [([], mine + theirs)]
        for index in Set(dice).map({ dice.firstIndex(of: $0)! }) {
            var rest = dice
            let die = rest.remove(at: index)
            for from in 1...25 {
                guard let next = moving(from, die) else { continue }
                all += next.sequences(rest).map { ([GamaoStep(from: from, die: die)] + $0.steps, $0.end) }
            }
        }
        return all
    }

    func legal(_ dice: [Int]) -> [(steps: [GamaoStep], end: [Int])] {
        let all = sequences(dice)
        let most = all.map(\.steps.count).max()!
        var best = all.filter { $0.steps.count == most }
        if most == 1, dice.count == 2, dice[0] != dice[1] {
            let highest = best.map { $0.steps[0].die }.max()!
            best.removeAll { $0.steps[0].die != highest }
        }
        return best
    }
}

private func play(_ state: GamaoState, _ moves: GamaoRules.Move...) throws -> GamaoState {
    try moves.reduce(state) { try #require(GamaoRules.applying($1, to: $0), "\($1) não é legal") }
}

private func isConserved(_ state: GamaoState) -> Bool {
    GamaoPlayer.allCases.allSatisfy { player in (0...25).reduce(0) { $0 + state.board.count(player, at: $1) } == 15 }
}

@Suite struct RulesTests {
    @Test func followsTheContract() throws {
        for seed in 0..<30 as Range<UInt64> {
            let scoring = GamaoRules.Scoring(
                target: GamaoRules.targets[Int(seed) % 5], countsGammons: seed % 2 == 0, usesCube: seed % 3 != 0)
            try checkRules(
                GamaoRules.self, options: .init(scoring: scoring, opponent: .person), seed: seed, maxMoves: 900,
                choose: { state, random in random.element(of: state.legalMoves) },
                invariant: { state in
                    #expect(isConserved(state))
                    #expect((1...24).allSatisfy {
                        state.board.count(.light, at: $0) == 0 || state.board.count(.dark, at: 25 - $0) == 0
                    })
                    #expect(state.winner != nil || !state.legalMoves.isEmpty)
                })
        }
    }

    @Test func agreesWithTheNaiveRules() throws {
        var random = SeededGenerator(seed: 4)
        var bothUsed = 0, oneUsed = 0, noneUsed = 0
        var duels: [(GamaoDuel, [Int])] = []
        // Posições de partidas ao acaso e posições soltas, com peças na barra e finais.
        for seed in 0..<12 as Range<UInt64> {
            var state = GamaoState(scoring: .init(target: 3), opponent: .person, random: SeededGenerator(seed: seed))
            for _ in 0..<150 {
                if state.phase == .moving, state.dice.count == state.remaining.count || state.dice[0] == state.dice[1] {
                    duels.append((state.board.duel(for: state.turn), state.remaining))
                }
                guard let move = random.element(of: state.legalMoves), let next = GamaoRules.applying(move, to: state)
                else { break }
                state = next
            }
        }
        while duels.count < 1200 {
            var (light, dark) = ([Int: Int](), [Int: Int]())
            let reach = random.chance(1, in: 2) ? 25 : 8
            for _ in 0..<random.int(below: 8) + 1 { light[random.int(below: reach) + 1, default: 0] += 1 }
            for _ in 0..<random.int(below: 6) + 1 {
                let point = random.int(below: 24) + 1
                if light[25 - point] == nil { dark[point, default: 0] += random.int(below: 2) + 1 }
            }
            guard let board = GamaoBoard(light: light, dark: dark) else { continue }
            let (a, b) = (random.int(below: 6) + 1, random.int(below: 6) + 1)
            duels.append((board.duel(for: .light), a == b ? [a, a, a, a] : [max(a, b), min(a, b)]))
        }
        for (duel, dice) in duels where duel.mine[0] < 15 {
            let legal = NaiveTable(duel).legal(dice).filter { !$0.steps.isEmpty }
            #expect(Set(duel.legalSteps(dice)) == Set(legal.map { $0.steps[0] }), "\(duel) \(dice)")
            let ends = duel.plays(dice).map { play in
                (0...25).map { Int(play.result.mine[$0]) } + (0...25).map { Int(play.result.theirs[$0]) }
            }
            #expect(Set(ends) == Set(legal.map(\.end)), "\(duel) \(dice)")
            #expect(Set(ends).count == ends.count, "posição repetida")
            for play in duel.plays(dice) { #expect(duel.legalSteps(dice).contains(play.first)) }
            switch legal.first?.steps.count {
            case nil: noneUsed += 1
            case dice.count: bothUsed += 1
            default: oneUsed += 1
            }
        }
        #expect(noneUsed > 20 && oneUsed > 20 && bothUsed > 200)
    }

    @Test func openingRollIsNeverADouble() throws {
        var starters: Set<GamaoPlayer> = []
        for seed in 0..<200 as Range<UInt64> {
            let state = try GamaoRules.newGame(options: .init(opponent: .person), seed: seed)
            #expect(state.dice[0] != state.dice[1] && state.phase == .moving && state.isOpening)
            #expect(state.turn == (state.dice[0] > state.dice[1] ? .light : .dark))
            starters.insert(state.turn)
        }
        #expect(starters.count == 2)
        #expect(GamaoBoard.start.pips(.light) == 167)
    }

    @Test func mustUseBothDiceWhenPossible() throws {
        // Andar 1 com a peça da 8 deixaria o 6 sem jogada, porque a casa 1 está fechada.
        let board = try #require(GamaoBoard(light: [8: 1, 7: 1], dark: [24: 2]))
        let steps = GamaoState(board: board, turn: .light, dice: [6, 1]).legalSteps
        #expect(Set(steps) == [GamaoStep(from: 8, die: 6), GamaoStep(from: 7, die: 1)])
    }

    @Test func mustUseTheHigherDieIfOnlyOneFits() throws {
        // Uma peça na 10: com 3 ou com 5 ela anda, mas depois nenhum dos dois serve.
        let board = try #require(GamaoBoard(light: [10: 1], dark: [25 - 2: 2, 5: 2]))
        let steps = GamaoState(board: board, turn: .light, dice: [3, 5]).legalSteps
        #expect(steps == [GamaoStep(from: 10, die: 5)])
    }

    @Test func barComesFirstAndMayBeShut() throws {
        let open = try #require(GamaoBoard(light: [25: 1, 6: 2], dark: [3: 2]))
        #expect(GamaoState(board: open, turn: .light, dice: [3, 2]).legalSteps == [GamaoStep(from: 25, die: 2)])
        let shut = try #require(GamaoBoard(light: [25: 1, 6: 2], dark: [1: 2, 2: 2, 3: 2, 4: 2, 5: 2, 6: 2]))
        let state = GamaoState(board: shut, turn: .light, dice: [3, 2])
        #expect(state.legalMoves == [.endTurn])
    }

    @Test func hitsSendToTheBar() throws {
        let board = try #require(GamaoBoard(light: [13: 2], dark: [25 - 8: 1, 6: 2]))
        let next = try play(GamaoState(board: board, turn: .light, dice: [5, 1]), .step(GamaoStep(from: 13, die: 5)))
        #expect(next.board.count(.dark, at: 25) == 1)
        #expect(next.trace.last?.isHit == true)
    }

    @Test func bearsOffOnlyFromHome() throws {
        let away = try #require(GamaoBoard(light: [7: 1, 3: 2], dark: [1: 2]))
        #expect(!GamaoState(board: away, turn: .light, dice: [4, 4]).legalSteps.contains(GamaoStep(from: 3, die: 4)))
        // Em casa, o 6 tira a peça mais atrasada, mesmo que ela esteja na 5.
        let home = try #require(GamaoBoard(light: [5: 1, 3: 2], dark: [1: 2]))
        #expect(Set(GamaoState(board: home, turn: .light, dice: [6, 6]).legalSteps) == [GamaoStep(from: 5, die: 6)])
    }

    @Test(arguments: [([20: 1], 1, 1), ([20: 1], 2, 1), ([12: 15], 1, 2), ([12: 14, 23: 1], 1, 3), ([12: 14, 25: 1], 1, 3)])
    func countsGammons(_ dark: [Int: Int], _ cube: Int, _ value: Int) throws {
        let board = try #require(GamaoBoard(light: [1: 1], dark: dark))
        for counts in [true, false] {
            let scoring = GamaoRules.Scoring(target: 11, countsGammons: counts, usesCube: true)
            let state = GamaoState(board: board, turn: .light, dice: [2, 1], scoring: scoring, cube: cube)
            let end = try play(state, .step(GamaoStep(from: 1, die: 2)))
            #expect(end.score == [(counts ? value : 1) * cube, 0])
            #expect(end.lastEnd?.kind.rawValue == value)
            #expect(end.phase == .between && end.legalMoves == [.nextGame])
        }
    }

    @Test func cubeChangesHands() throws {
        let scoring = GamaoRules.Scoring(target: 7, usesCube: true)
        let state = GamaoState(board: .start, turn: .light, dice: [], scoring: scoring)
        let offered = try play(state, .double)
        #expect(GamaoRules.seatToMove(in: offered) == GamaoPlayer.dark.seat)
        let taken = try play(offered, .accept)
        #expect(taken.cube == 2 && taken.cubeOwner == .dark && taken.turn == .light)
        #expect(taken.legalMoves == [.roll], "o dado agora é do outro lado")
        let refused = try play(offered, .decline)
        #expect(refused.score == [1, 0] && refused.lastEnd?.kind == .declined)
        #expect(GamaoState(board: .start, turn: .light, dice: []).legalMoves == [.roll], "sem o dado nas regras")
    }

    @Test func crawfordGameHasNoCube() throws {
        let scoring = GamaoRules.Scoring(target: 3, usesCube: true)
        let state = GamaoState(board: .start, turn: .light, dice: [], scoring: scoring, score: [1, 0])
        let crawford = try play(state, .double, .decline, .nextGame)
        #expect(crawford.score == [2, 0] && crawford.isCrawford)
        // O jogo seguinte volta a ter o dado: as escuras vencem este e podem dobrar no próximo.
        let board = try #require(GamaoBoard(light: [20: 1], dark: [1: 1]))
        var last = GamaoState(board: board, turn: .dark, dice: [2, 1], scoring: scoring, score: [2, 0])
        last = try play(last, .step(GamaoStep(from: 1, die: 2)), .nextGame)
        #expect(last.score == [2, 1] && last.isCrawford, "a primeira vez a um ponto do fim é o jogo de Crawford")
    }

    @Test func diceAndAnswersBlockUndo() throws {
        let scoring = GamaoRules.Scoring(target: 7, usesCube: true)
        var match = try Match<GamaoRules>(options: .init(scoring: scoring, opponent: .person), seed: 3)
        while case .step(let step) = match.state.legalMoves[0] { match.play(.step(step)) }
        #expect(match.canUndo, "os próprios passos podem ser desfeitos antes de passar a vez")
        match.play(.endTurn)
        #expect(match.canUndo)
        match.play(.roll)
        #expect(!match.canUndo, "o dado novo já apareceu")
    }
}
