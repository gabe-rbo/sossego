import SearchKit
import SuiteCore
import SuiteTestSupport
import Testing
@testable import DamasChinesasRules

private func options(
    _ players: Int = 2, teams: Bool = false, pieces: Int = 10, _ change: (inout DamasChinesasRules.Options) -> Void = { _ in }
) -> DamasChinesasRules.Options {
    var options = DamasChinesasRules.Options()
    options.players = players
    options.hasTeams = teams
    options.pieces = pieces
    options.opponent = .person
    change(&options)
    return options
}

private let everyTable: [DamasChinesasRules.Options] = [
    options(2), options(2, pieces: 15), options(3), options(4), options(4, teams: true), options(6), options(6, teams: true),
    options(2) { $0.hasLongHops = true }, options(3) { $0.canRestAnywhere = true }, options(2) { $0.canLeaveGoal = true },
    options(6) { ($0.hasLongHops, $0.canRestAnywhere, $0.canLeaveGoal, $0.countsBlockedGoal) = (true, true, true, false) },
]

/// A casa por linha (0 a 16, de cima para baixo) e posição na linha, a partir da esquerda.
private func hole(_ row: Int, _ index: Int) -> Int { (0..<Star.count).filter { Star.places[$0].row == row - 8 }[index] }

/// Uma partida de dois com poucas peças no caminho: o resto fica no próprio canto.
private func position(_ red: [Int], _ blue: [Int], _ options: DamasChinesasRules.Options = options(2), turn: Int = 0) -> StarState {
    func fill(_ own: [Int], _ other: [Int], _ corner: HoleSet) -> [Int] {
        Array((own + corner.filter { !own.contains($0) && !other.contains($0) }).prefix(10))
    }
    return StarState(options: options, pieces: [fill(red, blue, Star.corner(0)), fill(blue, red, Star.corner(3))], turn: turn)!
}

@Suite struct StarTests {
    @Test func theStarHasSixEqualCorners() {
        #expect(Star.places.count == 121)
        #expect((-8...8).map { row in Star.places.count { $0.row == row } } == [1, 2, 3, 4, 13, 12, 11, 10, 9, 10, 11, 12, 13, 4, 3, 2, 1])
        for point in 0..<6 {
            #expect(Star.corner(point).count == 10 && Star.corner(point, pieces: 15).count == 15)
            #expect(Set(Star.turns[point]) == Set(0..<121))
            // A ponta seguinte é a mesma, girada.
            #expect(HoleSet(Star.corner(0).map { Star.turns[point][$0] }) == Star.corner(point))
            #expect(HoleSet(Star.corner(point).map { hole in Star.places.firstIndex { place in
                (place.x, place.y, place.z) == (-Star.places[hole].x, -Star.places[hole].y, -Star.places[hole].z)
            }! }) == Star.corner((point + 3) % 6))
        }
        // De baixo, a ponta seguinte no sentido do relógio fica à esquerda.
        #expect(Star.corner(1).allSatisfy { Star.places[$0].column < 0 && Star.places[$0].row > 0 })
        #expect(Star.middle.count == 61)
        #expect((0..<121).allSatisfy { hole in Star.neighbors[hole].allSatisfy { $0 < 0 || Star.neighbors[$0].contains(hole) } })
    }

    /// Confere o alcance com uma busca escrita de outro jeito, em posições sorteadas.
    @Test func reachMatchesASlowSearch() {
        var random = SeededGenerator(seed: 11)
        let lines = [(2, 0), (1, 1), (-1, 1), (-2, 0), (-1, -1), (1, -1)]
        func at(_ column: Int, _ row: Int) -> Int? { Star.places.firstIndex { $0.column == column && $0.row == row } }
        for round in 0..<400 {
            let isLong = round.isMultiple(of: 2)
            let taken = Set(random.shuffled(0..<121).prefix(10 + random.int(below: 50)))
            let from = random.element(of: taken.sorted())!, others = taken.subtracting([from])
            var hops: Set<Int> = [], steps: Set<Int> = []
            func explore(_ hole: Int) {
                let place = Star.places[hole]
                for (dx, dy) in lines {
                    for gap in 1...(isLong ? 8 : 1) {
                        let line = (1...2 * gap).map { at(place.column + dx * $0, place.row + dy * $0) }
                        guard let landing = line.last!, line.allSatisfy({ $0 != nil }) else { continue }
                        guard line.enumerated().allSatisfy({ others.contains($1!) == ($0 == gap - 1) }) else { continue }
                        if landing != from, hops.insert(landing).inserted { explore(landing) }
                    }
                }
            }
            explore(from)
            for (dx, dy) in lines {
                if let next = at(Star.places[from].column + dx, Star.places[from].row + dy), !others.contains(next) { steps.insert(next) }
            }
            let reach = StarTables.shared.reach(from: from, occupied: HoleSet(others).bits, isLong: isLong)
            #expect(Set(HoleSet(bits: reach.steps)) == steps && Set(HoleSet(bits: reach.hops)) == hops)
        }
    }
}

@Suite struct DamasChinesasTests {
    @Test(arguments: everyTable) func rulesHold(_ options: DamasChinesasRules.Options) throws {
        for seed in 0..<4 as Range<UInt64> {
            try checkRules(
                DamasChinesasRules.self, options: options, seed: seed, maxMoves: 250,
                choose: { state, random in random.element(of: state.legalMoves) },
                invariant: { state in
                    #expect(state.occupied.count == options.pieces * options.players)
                    #expect(state.pieces.allSatisfy { $0 == $0.sorted() && $0.count == options.pieces })
                    guard state.ending == nil else { return }
                    let allowed = Star.middle | state.home(of: state.turn) | state.goal(of: state.turn)
                    #expect(options.canRestAnywhere || HoleSet(state.pieces[state.turn]).isSubset(of: allowed))
                })
        }
    }

    @Test func theFirstMoves() throws {
        // Quatro peças da frente com dois passos cada, e as três de trás com dois pulos cada.
        let state = DamasChinesasRules.newGame(options: options(), seed: 1)
        #expect(state.turn == 0 && state.legalMoves.count == 14)
        #expect(state.legalMoves.count { state.path(from: $0.from, to: $0.to)!.isHop } == 6)
        #expect((0..<40).contains { DamasChinesasRules.newGame(options: options { $0.starter = .random }, seed: $0).turn == 1 })
        #expect(DamasChinesasRules.newGame(options: options(4), seed: 1).pieces[2].allSatisfy { Star.corner(3).contains($0) })
    }

    @Test func aHopNeedsAPieceAndAnEmptyHole() {
        // Linha 8, a do meio: vermelha na 0, azuis na 1 e na 3.
        let state = position([hole(8, 0)], [hole(8, 1), hole(8, 3)])
        let trace = state.path(from: hole(8, 0), to: hole(8, 4))
        #expect(trace?.path == [hole(8, 0), hole(8, 2), hole(8, 4)] && trace?.isHop == true)
        #expect(!state.destinations(from: hole(8, 0)).contains(hole(8, 3)))
        // Duas peças juntas não se pulam.
        let blocked = position([hole(8, 0)], [hole(8, 1), hole(8, 2)])
        #expect(!blocked.destinations(from: hole(8, 0)).contains(hole(8, 3)))
        // Nem se mexe na peça do outro.
        #expect(DamasChinesasRules.applying(.init(from: hole(8, 1), to: hole(9, 1)), to: state) == nil)
        // Um passo não emenda em um pulo.
        let step = position([hole(8, 0)], [hole(8, 2)])
        #expect(!step.destinations(from: hole(8, 0)).contains(hole(8, 3)))
    }

    @Test func longHopsLandAtTheSameDistance() {
        let pieces = (red: [hole(8, 0)], blue: [hole(8, 2)])
        #expect(!position(pieces.red, pieces.blue).destinations(from: hole(8, 0)).contains(hole(8, 4)))
        let long = options(2) { $0.hasLongHops = true }
        #expect(position(pieces.red, pieces.blue, long).destinations(from: hole(8, 0)).contains(hole(8, 4)))
        // Uma peça antes do pouso atrapalha.
        #expect(!position(pieces.red, pieces.blue + [hole(8, 3)], long).destinations(from: hole(8, 0)).contains(hole(8, 4)))
    }

    @Test func otherCornersAreOnlyForPassing() {
        // A primeira casa da linha 7 já é da ponta de cima à esquerda, que não é de ninguém a dois.
        let corner = hole(7, 0), next = hole(8, 0)
        #expect(!Star.middle.contains(corner) && Star.middle.contains(next))
        let state = position([next], [])
        #expect(!state.destinations(from: next).contains(corner))
        #expect(position([next], [], options(2) { $0.canRestAnywhere = true }).destinations(from: next).contains(corner))
    }

    @Test func aPieceStaysInItsGoal() {
        // Vermelha na linha 3, a última do destino, com a frente livre.
        let blue = [hole(6, 5), hole(6, 6), hole(6, 7), hole(7, 5)]
        let red = [hole(3, 1)]
        func leaves(_ options: DamasChinesasRules.Options) -> Bool {
            position(red, blue, options).destinations(from: red[0]).contains { Star.places[$0].row >= -4 }
        }
        #expect(!leaves(options()) && leaves(options(2) { $0.canLeaveGoal = true }))
    }

    @Test func aBlockedGoalCounts() {
        // Nove vermelhas no destino, uma azul que não sai, e a última vermelha longe.
        let goal = Array(Star.corner(3))
        let red = Array(goal.dropFirst()) + [hole(8, 4)], blue = [goal[0]] + (0..<9).map { hole(12, $0) }
        #expect(StarState(options: options(), pieces: [red, blue], turn: 1)?.ending == .won([0]))
        #expect(StarState(options: options(2) { $0.countsBlockedGoal = false }, pieces: [red, blue], turn: 1)?.ending == nil)
        // Só com peças alheias, o destino não conta: é assim que a partida começa.
        #expect(DamasChinesasRules.newGame(options: options(), seed: 1).ending == nil)
    }

    @Test func partnersWinTogether() throws {
        let table = options(4, teams: true)
        func corners(_ list: [Int]) -> [[Int]] { list.map { Array(Star.corner($0)) } }
        // Os lugares 0 e 2 trocaram de ponta; falta uma peça do lugar 2.
        var pieces = corners([3, 1, 0, 4])
        let last = try #require(pieces[2].first { Star.neighbors[$0].contains { $0 >= 0 && Star.middle.contains($0) } })
        let outside = try #require(Star.neighbors[last].first { $0 >= 0 && Star.middle.contains($0) })
        pieces[2][pieces[2].firstIndex(of: last)!] = outside
        let swapped = pieces
        let state = try #require(StarState(options: table, pieces: swapped, turn: 2))
        #expect(state.ending == nil && state.isHome(0) && state.team(of: 0) == [0, 2])
        let end = try #require(DamasChinesasRules.applying(.init(from: outside, to: last), to: state))
        #expect(DamasChinesasRules.status(of: end) == .finished(.won(by: [Seat(0), Seat(2)])))
        // Quem já chegou não joga mais.
        let turns = try #require(StarState(options: table, pieces: swapped, turn: 3))
        #expect(turns.applying(turns.legalMoves[0])?.turn == 1)
    }

    @Test func aGameWithoutEndIsADraw() throws {
        var state = DamasChinesasRules.newGame(options: options(), seed: 1)
        while state.ending == nil {
            // Cada um só leva e traz a mesma peça.
            let back = state.lastMove == nil || state.moveCount < 2 ? state.legalMoves[0] : state.legalMoves.first {
                Star.ranks[state.point(of: state.turn)][$0.to] <= 4 && Star.ranks[state.point(of: state.turn)][$0.from] <= 4
            }
            let move = try #require(back)
            state = try #require(state.applying(move))
        }
        #expect(state.ending == .draw && state.moveCount == 2 * StarState.roundLimit)
    }

    @Test func impossiblePositionsAreRefused() {
        let corner = Array(Star.corner(0))
        #expect(StarState(options: options(), pieces: [corner, corner], turn: 0) == nil)
        #expect(StarState(options: options(), pieces: [corner], turn: 0) == nil)
        #expect(StarState(options: options(5), pieces: [corner, Array(Star.corner(3))], turn: 0) == nil)
        #expect(options(5).valid.players == 2 && options(3, teams: true, pieces: 15).valid == options(3))
    }

    @Test func seedIsStableForever() {
        let state = DamasChinesasRules.newGame(options: options(6) { $0.starter = .random }, seed: 2026)
        #expect(state.turn == 3 && state.pieces[1] == [65, 75, 76, 86, 87, 88, 98, 99, 100, 101])
    }

    @Test(arguments: everyTable) func eachPersonSeesTheirOwnCorner(_ options: DamasChinesasRules.Options) throws {
        for seed in 1...3 as ClosedRange<UInt64> {
            try checkRoom(DamasChinesasRules.self, options: options, seed: seed, rotates: false, maxMoves: 60,
                          choose: { state, random in random.element(of: state.legalMoves) },
                          inspect: { _, seat, view in #expect(view.viewer == seat.index && view.options.opponent.level != nil) })
        }
    }
}

@Suite struct ComputerTests {
    private func play(
        _ players: [StarComputer], _ options: DamasChinesasRules.Options, seed: UInt64
    ) throws -> StarState {
        var random = SeededGenerator(seed: seed)
        var state = DamasChinesasRules.newGame(options: options, seed: seed)
        // Uma abertura sorteada, só com jogadas para a frente.
        for _ in 0..<2 * options.players {
            let ranks = Star.ranks[state.point(of: state.turn)]
            let move = random.element(of: state.legalMoves.filter { ranks[$0.to] > ranks[$0.from] })!
            state = try #require(state.applying(move))
        }
        while state.ending == nil {
            let move = try players[state.turn].chooseMove(from: state, seat: Seat(state.turn), random: &random)
            state = try #require(DamasChinesasRules.applying(move, to: state))
        }
        return state
    }

    private func quick(_ level: ComputerLevel) -> StarComputer {
        var computer = StarComputer(level: level, timeLimit: nil)
        // O Mestre joga aqui com uma fração do esforço de verdade.
        if level == .mestre { (computer.skill.nodes, computer.skill.width) = (60_000, 100) }
        return computer
    }

    /// Todo nível termina a partida em todo tipo de mesa, só com jogadas legais.
    @Test(arguments: everyTable) func everyLevelFinishes(_ options: DamasChinesasRules.Options) throws {
        for level in ComputerLevel.allCases {
            var computer = quick(level)
            if level == .mestre { computer.skill.nodes = 5000 }
            let end = try play(Array(repeating: computer, count: options.players), options, seed: 5)
            #expect(end.ending != .draw, "\(level) não terminou em 200 rodadas")
        }
    }

    /// Com 15 peças os cantos ficam apertados: sem alguma escolha entre jogadas parecidas, os dois lados se travavam.
    @Test func crowdedCornersDoNotLock() throws {
        for seed in 0..<12 as Range<UInt64> {
            let computer = StarComputer(level: .intermediario, timeLimit: nil)
            let end = try play([computer, computer], options(2, pieces: 15), seed: seed)
            #expect(end.ending != .draw, "semente \(seed)")
        }
    }

    /// Cada nível vence o anterior, jogando de todos os lugares.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        for (players, games) in [(2, 12), (3, 12)] {
            var wins = 0
            for game in 0..<games {
                let place = game % players
                let table = (0..<players).map { quick($0 == place ? stronger : weaker) }
                if case .won(let seats) = try play(table, options(players), seed: UInt64(game / players)).ending, seats.contains(place) { wins += 1 }
            }
            print("torneio: \(stronger.name) venceu \(wins) de \(games) contra \(weaker.name), a \(players)")
            // Pelo acaso seria a metade a dois e um terço a três.
            #expect(players == 2 ? wins * 4 >= games * 3 : wins * 2 >= games)
        }
    }

    /// Sem ninguém no caminho, a travessia inteira cabe em pouco mais que as 27 jogadas do recorde conhecido.
    @Test func theRaceIsShort() throws {
        var table = options(3)
        table.opponent = .person
        let state = DamasChinesasRules.newGame(options: table, seed: 1)
        let board = StarBoard(state, me: 0, taste: .standard)
        var node = StarNode(state, board: board), moves = 0
        node.isAlone = true
        while !node.isWon {
            let move = try #require(try StarRace(width: 300).firstMove(from: node))
            node = node.applying(move)
            moves += 1
            try #require(moves < 40)
        }
        #expect((27...38).contains(moves))
    }
}
