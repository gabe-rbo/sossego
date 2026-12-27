import SuiteCore
import SuiteTestSupport
import Testing
@testable import LudoRules

private func options(_ base: LudoOptions = .traditional, _ players: Int = 4, _ change: (inout LudoOptions) -> Void = { _ in }) -> LudoOptions {
    var options = base
    options.players = players
    change(&options)
    return options
}

/// Todo tipo de mesa e cada regra ao menos uma vez.
private let everyTable: [LudoOptions] = [
    options(), options(.traditional, 2), options(.stars), options(.stars, 3), options(.quick), options(.quick, 2),
    options { $0.hasTeams = true }, options(.stars) { ($0.hasTeams, $0.tower) = (true, .wall) },
    options(.stars, 2) { $0.tower = .wall }, options(.traditional, 3) { ($0.tower, $0.hasThreeTries) = (.weak, true) },
]

/// Uma posição com as peças de cada lugar; as que faltam ficam na base.
private func position(_ steps: [[Int]], _ options: LudoOptions = options(), seat: Int = 0) -> LudoState {
    let full = (0..<options.players).map { seat in
        let own = seat < steps.count ? steps[seat] : []
        return own + Array(repeating: 0, count: options.pieces - own.count)
    }
    return LudoState(options: options, steps: full, seat: seat)!
}

private func randomMove(_ state: LudoState, _ random: inout SeededGenerator) -> LudoRules.Move? {
    state.die == nil ? .roll : random.element(of: state.movable).map { .advance($0) }
}

@Suite struct LudoTests {
    @Test(arguments: everyTable) func rulesHold(_ options: LudoOptions) throws {
        for seed in 0..<4 as Range<UInt64> {
            try checkRules(LudoRules.self, options: options, seed: seed, maxMoves: 500, choose: randomMove, invariant: { state in
                // Passar as casas por escrito e lê-las de volta confere se a posição é possível.
                #expect(LudoBoard(options: state.options, steps: state.board.list) == state.board)
                #expect(state.die == nil || !state.movable.isEmpty)
            })
        }
    }

    @Test func leavingTheYard() {
        let start = position([])
        #expect(start.rolling(6).movable == [0] && start.rolling(1).movable == [0])
        #expect(start.rolling(5).movable.isEmpty && start.rolling(5).turn.seat == 1)
        #expect(position([], options(.stars)).rolling(1).movable.isEmpty)
        #expect(LudoRules.newGame(options: .quick, seed: 1).board.list == Array(repeating: [1, 0], count: 4))
    }

    @Test func sixRollsAgain() throws {
        let out = try #require(position([]).rolling(6).applying(.advance(0)))
        #expect(out.board[0, 0] == 1 && out.turn.seat == 0 && out.die == nil)
        let on = try #require(out.rolling(1).applying(.advance(0)))
        #expect(on.board[0, 0] == 2 && on.turn.seat == 1)
        // Um seis sem ter o que mover também dá outra jogada.
        #expect(position([[57, 57, 57, 53]], options(.stars)).rolling(6).turn.seat == 0)
    }

    @Test func aCaptureSendsHome() throws {
        // A sexta casa das vermelhas é a quadragésima quinta das azuis.
        let state = position([[3], [45, 20]])
        let next = try #require(state.rolling(3).applying(.advance(0)))
        #expect(next.board.list[1] == [0, 20, 0, 0] && next.trace?.captures == [.init(seat: 1, piece: 0)])
        #expect(next.turn.seat == 1)
        let again = try #require(position([[3], [45]], options { $0.captureRollsAgain = true }).rolling(3).applying(.advance(0)))
        #expect(again.turn.seat == 0)
    }

    @Test func sheltersProtect() throws {
        // A casa da estrela só protege quando vale, e a de saída, sempre.
        let star = [[7], [48]]
        #expect(try #require(position(star).rolling(2).applying(.advance(0))).board[1, 0] == 0)
        #expect(try #require(position(star, options(.stars)).rolling(2).applying(.advance(0))).board[1, 0] == 48)
        let start = position([[12], [1]])
        #expect(try #require(start.rolling(2).applying(.advance(0))).board[1, 0] == 1)
    }

    @Test func towers() throws {
        let pair = [[3], [45, 45]]
        func table(_ tower: LudoOptions.Tower) -> LudoState { position(pair, options { ($0.tower, $0.exit) = (tower, .six) }) }
        #expect(table(.safe).rolling(3).movable.isEmpty && table(.safe).rolling(4).movable == [0])
        #expect(table(.wall).rolling(3).movable.isEmpty && table(.wall).rolling(4).movable.isEmpty && table(.wall).rolling(2).movable == [0])
        let fallen = try #require(table(.weak).rolling(3).applying(.advance(0)))
        #expect(fallen.board.list[1] == [0, 0, 0, 0] && fallen.trace?.captures.count == 2)
        // A própria torre não atrapalha ninguém da mesma cor.
        #expect(position([[3, 6, 6]], options { $0.tower = .wall }).rolling(3).movable.contains(0))
    }

    @Test func theLastStretch() throws {
        let bounced = try #require(position([[55]]).rolling(5).applying(.advance(0)))
        #expect(bounced.board[0, 0] == 54 && bounced.trace?.path == [55, 56, 57, 56, 55, 54])
        #expect(position([[55]], options(.stars)).rolling(5).movable.isEmpty)
        let home = try #require(position([[55]], options(.stars)).rolling(2).applying(.advance(0)))
        #expect(home.board.arrived(0) == 1 && home.turn.seat == 0)
        // Na reta final ninguém alcança ninguém: as casas não são da pista.
        #expect(home.board.square(0, 52) == nil && home.board.square(0, 51) == 50)
    }

    @Test func threeSixesPassTheTurn() throws {
        var state = position([[10]], options(.stars))
        for _ in 0..<2 { state = try #require(state.rolling(6).applying(.advance(0))) }
        #expect(state.board[0, 0] == 22 && state.turn.seat == 0)
        #expect(state.rolling(6).die == nil && state.rolling(6).turn.seat == 1 && state.rolling(6).board == state.board)
        #expect(state.rolling(5).die == 5)
    }

    @Test func threeTriesToLeave() {
        var state = position([], options { $0.hasThreeTries = true })
        for _ in 0..<2 {
            state = state.rolling(3)
            #expect(state.turn.seat == 0)
        }
        #expect(state.rolling(6).die == 6 && state.rolling(3).turn.seat == 1)
        // Com uma peça na pista, não há segunda tentativa.
        #expect(position([[52]], options(.stars) { $0.hasThreeTries = true }).rolling(6).turn.seat == 0)
        #expect(position([[55]], options(.stars) { $0.hasThreeTries = true }).rolling(5).turn.seat == 1)
    }

    @Test func winning() throws {
        let last = position([[57, 57, 57, 55], [40]])
        let end = try #require(last.rolling(2).applying(.advance(3)))
        #expect(end.winners == [0] && LudoRules.status(of: end) == .finished(.won(by: [Seat(0)])))
        #expect(LudoRules.seatToMove(in: end) == nil && end.applying(.roll) == nil)
    }

    @Test func partnersHelpEachOther() throws {
        let table = options { $0.hasTeams = true }
        let state = position([[57, 57, 57, 55], [], [57, 57, 57, 50], []], table)
        let first = try #require(state.rolling(2).applying(.advance(3)))
        #expect(first.winners.isEmpty && first.board.mover(for: 0) == 2)
        // Quem terminou anda com a peça que falta do parceiro.
        let helper = position([[57, 57, 57, 57], [], [57, 57, 57, 54], []], table).rolling(3)
        #expect(helper.mover == 2 && helper.turn.seat == 0)
        #expect(try #require(helper.applying(.advance(3))).winners == [0, 2])
        // Parceiros dividem a casa: a sexta das vermelhas é a trigésima segunda das verdes.
        let shared = try #require(position([[3], [], [32]], table).rolling(3).applying(.advance(0)))
        #expect(shared.board[2, 0] == 32 && shared.trace?.captures == [])
    }

    @Test func impossiblePositionsAreRefused() {
        let table = options()
        let rest = [[0, 0, 0, 0], [0, 0, 0, 0]]
        #expect(LudoState(options: table, steps: [[6, 0, 0, 0], [45, 0, 0, 0]] + rest, seat: 0) == nil)
        #expect(LudoState(options: table, steps: [[58, 0, 0, 0], [0, 0, 0, 0]] + rest, seat: 0) == nil)
        #expect(LudoState(options: table, steps: [[57, 57, 57, 57], [0, 0, 0, 0]] + rest, seat: 1) == nil)
        #expect(LudoState(options: table, steps: rest, seat: 0) == nil)
    }

    @Test func diceAreFairAndFixedBySeed() throws {
        var counts = Array(repeating: 0, count: 7), random = SeededGenerator(seed: 8)
        for seed in 0..<60 as Range<UInt64> {
            var state = LudoRules.newGame(options: .traditional, seed: seed)
            for _ in 0..<400 {
                guard let move = randomMove(state, &random), let next = state.applying(move) else { break }
                state = next
                if move == .roll { counts[state.lastRoll!.die] += 1 }
            }
        }
        let total = counts.reduce(0, +)
        #expect(counts[0] == 0 && counts[1...].allSatisfy { abs($0 * 6 - total) * 100 < total * 6 })
        var first = LudoRules.newGame(options: .traditional, seed: 2026), dice: [Int] = []
        let starter = first.turn.seat
        while dice.count < 8 {
            first = try #require(first.applying(first.die == nil ? .roll : .advance(first.movable[0])))
            if first.die != nil || first.trace == nil { dice.append(first.lastRoll!.die) }
        }
        #expect(starter == 2 && dice == [2, 5, 6, 5, 5, 6, 5, 6])
    }

    /// Cada um vê as mesmas cores e nunca os próximos dados.
    @Test(arguments: everyTable) func roomsHideTheDice(_ options: LudoOptions) throws {
        for seed in 1...3 as ClosedRange<UInt64> {
            try checkRoom(
                LudoRules.self, options: options, seed: seed, rotates: false, maxMoves: 300,
                imagine: { state, _, random in
                    var other = state
                    other.random = SeededGenerator(seed: random.next())
                    return other
                },
                choose: randomMove,
                inspect: { table, seat, view in
                    #expect(view.viewer == seat.index && view.board == table.board && view.movable == table.movable)
                })
        }
    }
}

@Suite struct LudoComputerTests {
    private func play(_ players: [LudoComputer], _ options: LudoOptions, seed: UInt64) throws -> LudoState {
        var state = LudoRules.newGame(options: options, seed: seed), random = SeededGenerator(seed: seed ^ 99)
        for _ in 0..<20_000 where state.winners.isEmpty {
            let seat = Seat(state.turn.seat)
            let move = try players[seat.index].chooseMove(from: LudoRules.observation(of: state, for: seat), seat: seat, random: &random)
            state = try #require(state.applying(move))
        }
        return state
    }

    @Test(arguments: everyTable) func everyLevelFinishes(_ options: LudoOptions) throws {
        for level in ComputerLevel.allCases {
            var computer = LudoComputer(level: level, timeLimit: nil)
            if level == .mestre { computer.skill.games = 10 }
            #expect(!(try play(Array(repeating: computer, count: options.players), options, seed: 3)).winners.isEmpty)
        }
    }

    /// Com sorte no meio, só muitas partidas mostram a diferença. O Mestre fica de fora porque demora; veja o teste seguinte.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst().prefix(3), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        for (table, percent) in [(options(.stars, 2), 50), (options(.traditional, 4), 25)] {
            let games = 1200
            var wins = 0
            for game in 0..<games {
                let place = game % table.players
                let players = (0..<table.players).map { LudoComputer(level: $0 == place ? stronger : weaker, timeLimit: nil) }
                if try play(players, table, seed: UInt64(game / table.players)).winners == [place] { wins += 1 }
            }
            print("torneio: \(stronger.name) venceu \(wins) de \(games) contra \(weaker.name), a \(table.players)")
            #expect(wins * 100 > games * (percent + 2))
        }
    }

    /// O Mestre só difere do Forte quando troca a jogada dele. Cada troca é julgada por muitas partidas novas, com os
    /// mesmos dados para as duas jogadas; no total, elas têm de ganhar mais partidas do que perdem.
    @Test func theMasterImprovesOnForte() throws {
        var master = LudoComputer(level: .mestre, timeLimit: nil)
        master.skill.games = 300
        let forte = LudoComputer(level: .forte, timeLimit: nil)
        var random = SeededGenerator(seed: 21), dice = SeededGenerator(seed: 22), switches = 0, gains = 0, losses = 0
        for seed in 0..<2 as Range<UInt64> {
            var state = LudoRules.newGame(options: options(.traditional, 2), seed: seed), turn = 0
            while state.winners.isEmpty {
                let seat = Seat(state.turn.seat), usual = try forte.chooseMove(from: state, seat: seat, random: &random)
                turn += 1
                if state.movable.count > 1, turn.isMultiple(of: 3) {
                    let other = try master.chooseMove(from: state, seat: seat, random: &random)
                    if other != usual {
                        switches += 1
                        let ends = try [usual, other].map { try #require(state.applying($0)) }
                        for _ in 0..<600 {
                            let luck = dice.next()
                            let won = ends.map { end in
                                var random = SeededGenerator(seed: luck)
                                return end.winners.isEmpty
                                    ? LudoTaste.playout(end.board, end.turn, random: &random, for: state.mover)
                                    : end.winners.contains(state.mover)
                            }
                            if won[1], !won[0] { gains += 1 }
                            if won[0], !won[1] { losses += 1 }
                        }
                    }
                }
                state = try #require(state.applying(usual))
            }
        }
        print("mestre: \(switches) trocas, \(gains) partidas ganhas e \(losses) perdidas")
        #expect(switches > 0 && gains > losses)
    }

    @Test func theMasterCannotSeeTheDice() throws {
        var computer = LudoComputer(level: .mestre, timeLimit: nil)
        computer.skill.games = 200
        let state = position([[3, 20, 30], [45, 10], [22], [5]]).rolling(3)
        var other = state
        other.random = SeededGenerator(seed: 555)
        var a = SeededGenerator(seed: 1), b = a
        #expect(try computer.chooseMove(from: state, seat: Seat(0), random: &a) == computer.chooseMove(from: other, seat: Seat(0), random: &b))
    }

    /// Capturar quem está a um passo da reta final vale mais que qualquer outra jogada.
    @Test(arguments: [ComputerLevel.intermediario, .forte, .mestre]) func theyCapture(_ level: ComputerLevel) throws {
        var computer = LudoComputer(level: level, timeLimit: nil)
        computer.skill.slips = 0
        let state = position([[10, 3], [45]], options(.traditional, 4)).rolling(3)
        var random = SeededGenerator(seed: 2)
        #expect(try computer.chooseMove(from: state, seat: Seat(0), random: &random) == .advance(1))
    }
}
