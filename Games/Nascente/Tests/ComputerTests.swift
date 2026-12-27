@testable import NascenteRules
import SuiteCore
import Testing

/// Partidas do computador contra ele mesmo.
private func play(_ options: NascenteOptions, _ seats: [NascenteComputer], seed: UInt64) throws -> NascenteState {
    var state = try Rules.newRoomGame(options: options, seed: seed), random = SeededGenerator(seed: seed &* 31 &+ 7), steps = 0
    while let seat = Rules.seatToMove(in: state) {
        let move = try seats[seat.index].chooseMove(from: Rules.observation(of: state, for: seat), seat: seat, random: &random)
        state = try #require(Rules.applying(move, to: state), "ilegal: \(move)")
        steps += 1
        try #require(steps < 8000)
    }
    return state
}

struct ComputerTests {
    /// Um lugar joga no nível de cima e os outros dois no de baixo, trocando de lugar no mesmo mapa. O acaso daria 33%.
    /// O torneio maior fica fora dos testes: aqui só se confere que a escada não quebrou.
    @Test(arguments: [(ComputerLevel.iniciante, ComputerLevel.casual), (.casual, .intermediario), (.intermediario, .forte), (.forte, .mestre)])
    func eachLevelBeatsThePrevious(low: ComputerLevel, high: ComputerLevel) throws {
        var wins = 0
        for game in 0..<240 {
            var seats = Array(repeating: NascenteComputer(level: low), count: 3)
            seats[game % 3] = NascenteComputer(level: high)
            if case .over(let winners) = try play(NascenteOptions(), seats, seed: UInt64(7000 + game / 3)).phase, winners == [game % 3] { wins += 1 }
        }
        print("# \(high) contra \(low): \(wins) de 240")
        #expect(wins > 80)
    }

    /// Todas as variantes chegam ao fim, só com jogadas legais.
    @Test func gamesEnd() throws {
        for (index, options) in variants().enumerated() {
            let state = try play(options, Array(repeating: NascenteComputer(level: .forte), count: options.players), seed: UInt64(40 + index))
            #expect(state.isOver)
            #expect(state.seats.contains { state.villageCount($0) > 2 }, "ninguém cresceu na variante \(index)")
        }
    }

    /// Muda tudo o que um lugar não vê e exige a mesma jogada.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 3), checked = 0
        let player = NascenteComputer(level: level)
        for seed in 0..<3 {
            var state = try Rules.newGame(options: NascenteOptions(), seed: UInt64(seed))
            for step in 0..<300 {
                guard let seat = Rules.seatToMove(in: state) else { break }
                let view = Rules.observation(of: state, for: seat)
                if step % 9 == 0 {
                    var other = state, first = SeededGenerator(seed: 9), second = first
                    let me = seat.index, hidden = state.terrain.indices.filter { !state.seen[me].contains($0) }
                    for tile in hidden { (other.terrain[tile], other.goods[tile]) = (.wood, .game) }
                    for rival in state.seats where rival != me { (other.food[rival], other.skills[rival], other.seen[rival]) = (99, .max >> 4, TileSet(all: state.grid.count)) }
                    other.troops.removeAll { hidden.contains($0.tile) }
                    let fake = Rules.observation(of: other, for: seat)
                    #expect(fake == view)
                    #expect(try player.chooseMove(from: view, seat: seat, random: &first) == player.chooseMove(from: fake, seat: seat, random: &second))
                    checked += 1
                }
                state = try #require(Rules.applying(try player.chooseMove(from: view, seat: seat, random: &random), to: state))
            }
        }
        #expect(checked >= 60)
    }

    /// Quem amanhece dentro da última capital inimiga a toma.
    @Test(arguments: ComputerLevel.allCases) func takesTheCapital(level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 2)
        let end = NascenteOptions().grid.count - 1, state = field([troop(.spear, end), troop(.spear, 5)])
        #expect(try NascenteComputer(level: level).chooseMove(from: Rules.observation(of: state, for: Seat(0)), seat: Seat(0), random: &random) == .take(end))
    }
}
