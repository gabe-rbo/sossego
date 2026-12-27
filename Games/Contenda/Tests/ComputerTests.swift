import Foundation
import SuiteCore
import Testing
@testable import ContendaRules

/// Partidas do computador contra ele mesmo.
enum Arena {
    static func play(_ options: ContendaOptions, _ seats: [ContendaComputer], seed: UInt64, rounds: Int = 60) throws -> ContendaState {
        var state = try ContendaRules.newRoomGame(options: options, seed: seed), random = SeededGenerator(seed: seed &* 31 &+ 7)
        while let seat = ContendaRules.seatToMove(in: state), state.table.round <= rounds {
            let move = try seats[seat.index].chooseMove(from: ContendaRules.observation(of: state, for: seat), seat: seat, random: &random)
            state = try #require(ContendaRules.applying(move, to: state), "ilegal: \(move)")
        }
        return state
    }
}

@Suite struct ComputerTests {
    /// Um lugar joga no nível de cima e os outros três no de baixo, trocando de lugar no mesmo mapa. O acaso daria 25%.
    /// O torneio maior, com o Forte e o Mestre, fica fora dos testes: aqui só se confere que a escada não quebrou.
    @Test(arguments: [(ComputerLevel.iniciante, ComputerLevel.casual), (.casual, .intermediario)])
    func eachLevelBeatsThePrevious(low: ComputerLevel, high: ComputerLevel) throws {
        var wins = 0
        for game in 0..<80 {
            var seats = Array(repeating: ContendaComputer(level: low), count: 4)
            seats[game % 4] = ContendaComputer(level: high)
            if case .over(let winner, _) = try Arena.play(ContendaOptions(), seats, seed: UInt64(5000 + game / 4)).table.phase, winner == game % 4 { wins += 1 }
        }
        print("# \(high) contra \(low): \(wins) de 80")
        #expect(wins > 24)
    }

    /// Todas as variantes chegam ao fim, só com jogadas legais.
    @Test(arguments: ContendaOptions.playerRange) func gamesEnd(players: Int) throws {
        for (index, rules) in [ContendaOptions.classic, .open, .quick].enumerated() {
            for map in ContendaOptions.Map.allCases {
                var options = rules
                (options.players, options.map) = (players, map)
                let state = try Arena.play(options, Array(repeating: ContendaComputer(level: .casual), count: players), seed: UInt64(40 + index))
                #expect(state.table.isOver, "\(players) lugares, variante \(index), \(map)")
            }
        }
    }

    /// Muda tudo o que um lugar não vê e exige a mesma jogada.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 3), checked = 0
        let quick = ContendaComputer(level: .iniciante), player = ContendaComputer(level: level)
        for seed in 0..<3 {
            var state = try ContendaRules.newGame(options: ContendaOptions(), seed: UInt64(seed))
            for step in 0..<200 {
                guard let seat = ContendaRules.seatToMove(in: state) else { break }
                let view = ContendaRules.observation(of: state, for: seat)
                if step % 9 == 0 {
                    var other = state, first = SeededGenerator(seed: 9), second = first
                    _ = other.dice.next()
                    // Junta as cartas dos outros com o monte e distribui de novo. Os objetivos deles também mudam.
                    let others = state.table.seats.filter { $0 != seat.index }
                    var pool = random.shuffled(others.flatMap { state.hands[$0] } + state.deck)
                    for rival in others {
                        other.hands[rival] = Array(pool.suffix(state.hands[rival].count)).sorted()
                        pool.removeLast(state.hands[rival].count)
                        other.goals[rival] = .garrisons(17)
                    }
                    other.deck = pool
                    let fake = ContendaRules.observation(of: other, for: seat)
                    #expect(fake == view)
                    #expect(try player.chooseMove(from: view, seat: seat, random: &first) == player.chooseMove(from: fake, seat: seat, random: &second))
                    checked += 1
                }
                state = try #require(ContendaRules.applying(try quick.chooseMove(from: view, seat: seat, random: &random), to: state))
            }
        }
        #expect(checked >= 15)
    }

    /// Com a vitória a um ataque quase certo, todos menos os iniciantes atacam ali.
    @Test(arguments: [ComputerLevel.intermediario, .forte, .mestre]) func takesTheWin(level: ComputerLevel) throws {
        var state = try ContendaRules.newGame(options: ContendaOptions(), seed: 1), random = SeededGenerator(seed: 2)
        let world = state.table.world, target = 0, base = world.neighbors[target][0]
        state.goals[0] = .lands(23)
        for (index, place) in (0..<world.count).filter({ $0 != target && $0 != base }).enumerated() {
            state.table.owner[place] = index < 21 ? 0 : Int8(1 + index % 3)
            state.table.troops[place] = 2
        }
        (state.table.owner[target], state.table.troops[target]) = (1, 1)
        (state.table.owner[base], state.table.troops[base]) = (0, 9)
        (state.table.turn, state.table.round, state.table.phase, state.table.reserve) = (0, 5, .attack, 0)
        for _ in 0..<12 {
            guard case .attack = state.table.phase else { break }
            let move = try ContendaComputer(level: level).chooseMove(from: ContendaRules.observation(of: state, for: Seat(0)), seat: Seat(0), random: &random)
            guard case .assault(_, let to, _) = move else { Issue.record("parou: \(move)"); return }
            _ = to
            state = try #require(ContendaRules.applying(move, to: state))
            if case .occupy = state.table.phase { state = try #require(ContendaRules.applying(.occupy(0), to: state)) }
        }
        #expect(state.table.phase == .over(winner: 0, .goal))
    }

    /// As chances conferem com partidas de dados sorteadas.
    @Test(arguments: [2, 3]) func oddsMatchRolls(defenseDice: Int) {
        var random = SeededGenerator(seed: 5)
        for (attack, defense) in [(4, 2), (9, 6), (15, 15), (30, 22)] {
            var wins = 0
            for _ in 0..<4000 {
                var (a, d) = (attack, defense)
                while a > 1, d > 0 {
                    let mine = (0..<min(3, a - 1)).map { _ in random.int(below: 6) }.sorted(by: >)
                    let theirs = (0..<min(defenseDice, d)).map { _ in random.int(below: 6) }.sorted(by: >)
                    for (x, y) in zip(mine, theirs) { if x > y { d -= 1 } else { a -= 1 } }
                }
                if d == 0 { wins += 1 }
            }
            #expect(abs(Double(wins) / 4000 - Double(Odds.with(defenseDice: defenseDice).chance(attack, defense))) < 0.035)
        }
    }
}
