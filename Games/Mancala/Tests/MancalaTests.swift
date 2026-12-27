import SearchKit
import SuiteCore
import SuiteTestSupport
import Testing
@testable import MancalaRules

/// A mesma regra contada de outro jeito: cada lado vê a volta a partir da própria primeira casa.
private struct NaiveBoard {
    var houses: [[Int]], stores = [0, 0]
    let rules: MancalaRuleSet

    init(_ rules: MancalaRuleSet) {
        self.rules = rules
        houses = Array(repeating: Array(repeating: rules.seeds, count: 6), count: 2)
    }

    /// Devolve o próximo a jogar.
    mutating func play(_ index: Int, by player: Int) -> Int {
        let other = 1 - player
        var seeds = houses[player][index], place = index
        houses[player][index] = 0
        while seeds > 0 {
            place = (place + 1) % 13
            if place < 6 { houses[player][place] += 1 } else if place == 6 { stores[player] += 1 } else { houses[other][place - 7] += 1 }
            seeds -= 1
        }
        if place < 6, houses[player][place] == 1, rules.capturesAgainstEmpty || houses[other][5 - place] > 0 {
            stores[player] += 1 + houses[other][5 - place]
            houses[player][place] = 0
            houses[other][5 - place] = 0
        }
        for side in 0...1 where houses[side].allSatisfy({ $0 == 0 }) {
            stores[rules.sweep == .owner ? 1 - side : side] += houses[1 - side].reduce(0, +)
            houses[1 - side] = Array(repeating: 0, count: 6)
        }
        return place == 6 && rules.givesExtraTurn ? player : other
    }

    var pits: [Int] { houses[0] + [stores[0]] + houses[1] + [stores[1]] }
}

private func rules(_ seed: UInt64) -> MancalaRuleSet {
    MancalaRuleSet(seeds: 3 + Int(seed % 4), givesExtraTurn: seed % 3 != 0, capturesAgainstEmpty: seed % 5 < 2,
                   sweep: seed % 7 < 3 ? .finisher : .owner)
}

private func position(_ pits: [Int], _ side: MancalaSide = .south, seeds: Int = 4, _ edit: (inout MancalaRuleSet) -> Void = { _ in })
    throws -> MancalaPosition {
    var rules = MancalaRuleSet(seeds: seeds)
    edit(&rules)
    return try #require(MancalaPosition(pits: pits, sideToMove: side, rules: rules))
}

@Suite struct RulesTests {
    @Test func followsTheContract() throws {
        for seed in 0..<60 as Range<UInt64> {
            let rules = rules(seed)
            try checkRules(
                MancalaRules.self, options: .init(rules: rules, opponent: .person), seed: seed,
                choose: { state, random in random.element(of: state.position.legalHouses) },
                invariant: { state in
                    #expect(state.position.counts.reduce(0, +) == rules.seeds * 12, "nenhuma semente some")
                    #expect(state.position.isOver || !state.position.legalHouses.isEmpty)
                })
        }
    }

    @Test func agreesWithTheNaiveRules() throws {
        var random = SeededGenerator(seed: 9)
        var laps = 0, extras = 0, ownEnds = 0
        for seed in 0..<1500 as Range<UInt64> {
            let rules = rules(seed)
            var state = try MancalaRules.newGame(options: .init(rules: rules, opponent: .person), seed: seed)
            var naive = NaiveBoard(rules)
            while !state.position.isOver {
                let position = state.position, side = position.sideToMove
                #expect(position.legalHouses == (0..<6).filter { naive.houses[Int(side.rawValue)][$0] > 0 }.map { $0 + side.firstHouse })
                let house = random.element(of: position.legalHouses)!
                if position[house] >= 13 { laps += 1 }
                // O passo a passo da tela refaz a mesma jogada.
                let trace = position.trace(of: house)
                #expect(trace.sown.count == position[house] && trace.sown.last == position.landing(of: house))
                var replay = position.counts
                replay[house] = 0
                for pit in trace.sown { replay[pit] += 1 }
                for pit in trace.captured { replay[side.store] += replay[pit]; replay[pit] = 0 }
                if let sweeper = trace.sweeper {
                    for pit in Array(0..<6) + Array(7..<13) { replay[sweeper.store] += replay[pit]; replay[pit] = 0 }
                }

                state = try #require(MancalaRules.applying(house, to: state))
                let next = naive.play(house - side.firstHouse, by: Int(side.rawValue))
                #expect(state.position.counts == naive.pits && replay == naive.pits)
                if state.position.isOver {
                    if position.legalHouses == [house] { ownEnds += 1 }
                } else {
                    #expect(Int(state.position.sideToMove.rawValue) == next)
                    #expect(state.playsAgain == (next == Int(side.rawValue)))
                    extras += state.playsAgain ? 1 : 0
                }
            }
        }
        // As partidas passaram pelos casos raros.
        #expect(laps > 50 && extras > 1000 && ownEnds > 50, "\(laps) \(extras) \(ownEnds)")
    }

    @Test func aFullLapSkipsTheOtherStoreAndEndsAtHome() throws {
        // Treze sementes dão a volta inteira e a última cai na casa de onde saíram, que estava vazia: captura.
        let start = try position([0, 0, 13, 0, 0, 1, 5, 2, 2, 2, 3, 2, 2, 16])
        #expect(start.landing(of: 2) == 2)
        let next = start.playing(2)
        #expect(next[MancalaSide.north.store] == 16)
        #expect(next.counts == [1, 1, 0, 1, 1, 2, 5 + 1 + 1 + 4, 3, 3, 3, 0, 3, 3, 16])
        #expect(start.trace(of: 2).captured == [2, 10])
    }

    @Test func endingInYourStoreGivesAnotherTurn() throws {
        #expect(MancalaPosition().playing(2).sideToMove == .south)
        #expect(MancalaPosition().playing(1).sideToMove == .north)
        #expect(MancalaPosition(rules: .init(givesExtraTurn: false)).playing(2).sideToMove == .north)
    }

    @Test func capturesNeedSeedsInFrontUnlessTheRuleSaysOtherwise() throws {
        // Da casa 0 a semente cai na casa 1, vazia. À frente dela está a casa 11.
        for (front, always, gain) in [(6, false, 7), (0, false, 0), (0, true, 1)] {
            let start = try position([1, 0, 0, 0, 4, 0, 10, 1, 1, 1, 1, front, 1, 28 - front]) { $0.capturesAgainstEmpty = always }
            let next = start.playing(0)
            #expect(next.store(of: .south) == 10 + gain)
            #expect(next.sideToMove == .north)
        }
    }

    @Test func emptyingASideEndsTheGame() throws {
        for sweep in MancalaRuleSet.Sweep.allCases {
            let state = MancalaState(position: try position([0, 0, 0, 0, 0, 1, 20, 1, 2, 0, 0, 0, 0, 24]) { $0.sweep = sweep })
            let next = try #require(MancalaRules.applying(5, to: state))
            #expect(next.position.isOver && !next.playsAgain)
            #expect(next.position.counts == (sweep == .owner
                ? [0, 0, 0, 0, 0, 0, 21, 0, 0, 0, 0, 0, 0, 27] : [0, 0, 0, 0, 0, 0, 24, 0, 0, 0, 0, 0, 0, 24]))
            #expect(MancalaRules.status(of: next) == .finished(sweep == .owner ? .won(by: [Seat(1)]) : .draw))
            #expect(MancalaRules.applying(7, to: next) == nil)
        }
    }

    @Test func rejectsIllegalMoves() throws {
        let start = try MancalaRules.newGame(options: .init(opponent: .person), seed: 1)
        for house in [-1, 6, 7, 13, 14] { #expect(MancalaRules.applying(house, to: start) == nil) }
        let next = try #require(MancalaRules.applying(2, to: start))
        #expect(MancalaRules.applying(2, to: next) == nil, "casa vazia")
        #expect(MancalaPosition(pits: Array(repeating: 1, count: 14), sideToMove: .south) == nil)
        #expect(throws: MancalaRules.InvalidOptions.self) {
            try MancalaRules.newGame(options: .init(rules: .init(seeds: 9)), seed: 1)
        }
    }
}

@Suite struct ComputerTests {
    /// Com poucas sementes nas casas, a jogada do computador é a que uma busca completa e simples escolheria.
    @Test(arguments: [ComputerLevel.forte, .mestre])
    func playsTheEndPerfectly(_ level: ComputerLevel) throws {
        /// Diferença final para o sul.
        func value(_ position: MancalaPosition) -> Int {
            if position.isOver { return position.store(of: .south) - position.store(of: .north) }
            let values = position.legalHouses.map { value(position.playing($0)) }
            return position.sideToMove == .south ? values.max()! : values.min()!
        }
        var random = SeededGenerator(seed: 3), checked = 0, seed: UInt64 = 0
        while checked < 40 {
            seed += 1
            var position = MancalaPosition(rules: rules(seed))
            while !position.isOver, position.counts.reduce(0, +) - position.store(of: .south) - position.store(of: .north) > 9 {
                position = position.playing(random.element(of: position.legalHouses)!)
            }
            if position.isOver { continue }
            checked += 1
            let house = try MancalaComputer(level: level, timeLimit: nil).chooseMove(
                from: position, seat: position.sideToMove.seat, random: &random)
            let best = value(position), got = value(position.playing(house))
            // O Forte enxerga menos longe: basta não perder o resultado.
            #expect(level == .mestre ? got == best : got.signum() == best.signum())
        }
    }

    /// Cada nível vence o anterior com folga, em aberturas sorteadas que os dois jogam dos dois lados.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let pairs = stronger == .mestre ? 10 : 30
        func player(_ level: ComputerLevel) -> MancalaComputer {
            var computer = MancalaComputer(level: level, timeLimit: nil)
            // O Mestre joga com uma fração do esforço de verdade.
            if level == .mestre { computer.skill.nodes /= 10 }
            return computer
        }
        let players = [player(stronger), player(weaker)]
        var points = 0
        for pair in 0..<pairs {
            var random = SeededGenerator(seed: UInt64(pair) &* 7919 &+ 5)
            var start = MancalaState(position: MancalaPosition())
            for _ in 0..<3 { start = start.applying(random.element(of: start.position.legalHouses)!)! }
            for strongSeat in 0..<2 {
                var state = start
                while let seat = MancalaRules.seatToMove(in: state) {
                    let move = try players[seat.index == strongSeat ? 0 : 1].chooseMove(
                        from: MancalaRules.observation(of: state, for: seat), seat: seat, random: &random)
                    state = try #require(MancalaRules.applying(move, to: state))
                }
                points += state.winner.map { $0.seat.index == strongSeat ? 2 : 0 } ?? 1
            }
        }
        print("torneio: \(stronger.name) fez \(points) de \(pairs * 4) meios pontos contra \(weaker.name)")
        #expect(points * 100 >= pairs * 4 * 62)
    }
}
