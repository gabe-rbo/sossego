@testable import DominoRules
import SuiteCore
import SuiteTestSupport
import Testing

private func tiles(_ text: String) -> [DominoTile] {
    text.split(separator: " ").map { DominoTile($0.first!.wholeNumberValue!, $0.last!.wholeNumberValue!) }
}

/// A última peça de quem joga, com as pontas já na mesa.
private func strike(_ last: String, on line: [(String, DominoEnd)], options: DominoOptions = .init(),
                    others: [String] = ["01 02", "00 03", "04 05"]) throws -> DominoState {
    let hands = [tiles(last)] + others.map(tiles)
    let state = DominoState(
        options: options, hands: Array(hands.prefix(options.seatCount)),
        played: line.map { (tiles($0.0)[0], $0.1) }, turn: 0)
    let move = try #require(state.legalMoves.first)
    return try #require(DominoRules.applying(move, to: state))
}

@Suite struct RulesTests {
    /// Combinações que cobrem cada opção.
    static let variants: [DominoOptions] = DominoOptions.Table.allCases.flatMap { table in
        DominoOptions.Scoring.allCases.flatMap { scoring in
            DominoOptions.Stock.allCases.flatMap { stock in
                DominoOptions.BlockedTie.allCases.map { tie in
                    DominoOptions(
                        table: table, scoring: scoring, length: tie == .nobody ? .short : .normal, stock: stock,
                        opener: stock == .pass ? .highestDouble : .winner,
                        blockedCount: tie == .nobody ? .team : .player, blockedTie: tie, redeals: tie == .lockerLoses)
                }
            }
        }
    }

    @Test(arguments: variants)
    func followsTheContract(_ options: DominoOptions) throws {
        for seed in 0..<6 as Range<UInt64> {
            let match = try checkRules(
                DominoRules.self, options: options, seed: seed, maxMoves: 3000,
                choose: { state, random in random.element(of: state.legalMoves) },
                invariant: { state in
                    let all = state.hands.joined() + state.stock + state.line.placed.map(\.tile)
                    #expect(all.count == 28 && Set(all).count == 28)
                    for (a, b) in zip(state.line.placed, state.line.placed.dropFirst()) { #expect(a.right == b.left) }
                    #expect(state.winner != nil || !state.legalMoves.isEmpty)
                    if options.table != .duel { #expect(state.stock.isEmpty) }
                })
            #expect(match.status.isFinished, "a partida não chegou ao fim")
        }
    }

    @Test func firstRoundOpensWithTheHighestDouble() throws {
        for seed in 0..<40 as Range<UInt64> {
            let pairs = try DominoRules.newGame(options: .init(), seed: seed)
            #expect(pairs.hands[pairs.turn].contains(DominoTile(6, 6)))
            #expect(pairs.legalMoves == [.play(DominoTile(6, 6), .right)])
            let duel = try DominoRules.newGame(options: .init(table: .duel), seed: seed)
            let dealt = duel.hands.joined(), first = try #require(duel.openingTile)
            #expect(dealt.filter(\.isDouble).max().map { $0 == first } ?? (dealt.max() == first))
            #expect(duel.stockCount == 14)
        }
    }

    /// Batida simples 1, carroça 2, lá e lô 3, cruzada 4.
    @Test func strikesScoreByKind() throws {
        let simple = try strike("26", on: [("66", .right), ("63", .right)])
        #expect(simple.result?.kind == .simple && simple.scores == [1, 0])
        let double = try strike("33", on: [("66", .right), ("63", .right)])
        #expect(double.result?.kind == .double && double.scores == [2, 0])
        let both = try strike("36", on: [("66", .right), ("64", .right), ("43", .right)])
        #expect(both.result?.kind == .bothEnds && both.scores == [3, 0])
        let crossed = try strike("55", on: [("56", .right), ("63", .right), ("35", .right)])
        #expect(crossed.result?.kind == .crossed && crossed.scores == [4, 0])
        // As pontas iguais não fazem lá e lô de uma peça simples.
        let sameEnds = try strike("52", on: [("56", .right), ("63", .right), ("35", .right)])
        #expect(sameEnds.result?.kind == .simple)
        #expect(simple.legalMoves == [.nextRound] && DominoRules.seatToMove(in: simple) == Seat(0))
    }

    @Test func pipScoringCountsTheOpponents() throws {
        let state = try strike("26", on: [("66", .right), ("63", .right)], options: .init(scoring: .pips))
        // Só as mãos dos lugares 1 e 3: 1 + 2 e 4 + 5.
        #expect(state.scores == [12, 0] && state.result?.pips == [0, 3, 3, 9])
    }

    /// Jogar a última peça com sena fecha as duas pontas.
    @Test(arguments: [
        (DominoOptions(), ["06 12", "01", "00", "34"], 0, 1),
        (DominoOptions(), ["06 55", "01", "00", "02"], 1, 1),
        (DominoOptions(blockedCount: .player), ["06 55", "01 03", "00", "02 11"], 0, 1),
        (DominoOptions(), ["06 12", "01", "00", "02"], -1, 0),
        (DominoOptions(blockedTie: .lockerLoses), ["06 12", "01", "00", "02"], 1, 1),
        (DominoOptions(scoring: .pips), ["06 12", "01 11", "00", "34"], 0, 10),
    ])
    func blockedGames(_ options: DominoOptions, _ hands: [String], _ winner: Int, _ points: Int) throws {
        // Todas as senas já saíram, menos a que fecha: 6 à esquerda e 0 à direita.
        let line = ["66", "61", "14", "46", "62", "25", "56", "63", "30"].map { (tiles($0)[0], DominoEnd.right) }
        var state = DominoState(options: options, hands: hands.map(tiles), played: line, turn: 0)
        state = try #require(DominoRules.applying(.play(DominoTile(0, 6), .right), to: state))
        let result = try #require(state.result)
        #expect(result.kind == .blocked && result.seat == 0)
        #expect(result.team == (winner < 0 ? nil : winner) && result.points == points)
    }

    @Test func drawingFollowsTheOption() throws {
        let line = [(DominoTile(6, 6), DominoEnd.right)]
        func start(_ stock: DominoOptions.Stock) -> DominoState {
            DominoState(options: .init(table: .duel, stock: stock), hands: [tiles("12 34"), tiles("16 26")],
                        stock: tiles("36 45 00"), played: line, turn: 0)
        }
        #expect(start(.pass).legalMoves == [.pass])
        var state = start(.drawOne)
        #expect(state.legalMoves == [.draw])
        state = try #require(DominoRules.applying(.draw, to: state))
        #expect(state.legalMoves == [.pass], "comprou uma e ela não serviu")
        state = start(.drawUntilFits)
        for _ in 0..<3 { state = try #require(DominoRules.applying(.draw, to: state)) }
        #expect(state.stockCount == 0)
        #expect(state.legalMoves.contains(.play(DominoTile(3, 6), .right)))
    }

    @Test func winnerOpensWithAnyTile() throws {
        var state = try strike("26", on: [("66", .right), ("63", .right)])
        state = try #require(DominoRules.applying(.nextRound, to: state))
        #expect(state.turn == 0 && state.legalMoves.count == 7 && state.roundNumber == 2)
        var fixed = try strike("26", on: [("66", .right), ("63", .right)], options: .init(opener: .highestDouble))
        fixed = try #require(DominoRules.applying(.nextRound, to: fixed))
        #expect(fixed.legalMoves == [.play(DominoTile(6, 6), .right)])
    }

    /// Cada um por si, quem bate marca sozinho e contra os três.
    @Test func soloScoresAgainstEveryone() throws {
        let state = try strike("26", on: [("66", .right), ("63", .right)], options: .init(table: .solo, scoring: .pips))
        #expect(state.scores == [15, 0, 0, 0] && state.result?.team == 0)
    }

    @Test(arguments: [(DominoOptions.BlockedTie.nobody, Int?.none), (.lockerLoses, 2)])
    func soloBlockedTies(_ tie: DominoOptions.BlockedTie, _ winner: Int?) throws {
        // Quem tranca e quem está à frente empatam em um ponto.
        let line = ["66", "61", "14", "46", "62", "25", "56", "63", "30"].map { (tiles($0)[0], DominoEnd.right) }
        var state = DominoState(options: .init(table: .solo, blockedTie: tie), hands: ["06 01", "12", "01", "34"].map(tiles),
                                played: line, turn: 0)
        state = try #require(DominoRules.applying(.play(DominoTile(0, 6), .right), to: state))
        #expect(state.result?.kind == .blocked && state.result?.team == winner)
        #expect(state.scores == (winner == nil ? [0, 0, 0, 0] : [0, 0, 1, 0]))
    }

    /// A carroça na ponta conta os dois lados, e a batida soma o que sobrou sem os quebrados.
    @Test func endsScoreInFives() throws {
        func after(_ text: String, _ end: DominoEnd, on line: [String]) throws -> DominoState {
            let state = DominoState(options: .init(scoring: .ends), hands: ["\(text) 00", "01 02", "03", "04 05"].map(tiles),
                                    played: line.map { (tiles($0)[0], .right) }, turn: 0)
            return try #require(DominoRules.applying(.play(tiles(text)[0], end), to: state))
        }
        #expect(try after("55", .right, on: []).scores == [10, 0])
        #expect(try after("14", .right, on: []).scores == [5, 0])
        #expect(try after("56", .right, on: ["55"]).scores == [0, 0])
        // 5-5 de um lado e 0 do outro.
        #expect(try after("05", .right, on: ["55"]).scores == [10, 0])
        // 6 e 4: dez.
        let ten = try after("34", .right, on: ["66", "63"])
        #expect(ten.line.endsSum == 16 && ten.scores == [0, 0])
        let marked = try after("44", .right, on: ["26", "64"])
        #expect(marked.line.endsSum == 10 && marked.scores == [10, 0] && marked.events.last?.points == 10)

        // Sobram 3 + 9 com os adversários: dez.
        let over = try strike("36", on: [("66", .right), ("64", .right), ("43", .right)], options: .init(scoring: .ends))
        #expect(over.result?.points == 10 && over.scores[0] == 10 + (over.events.last?.points ?? 0))
    }

    @Test func theMatchIsDecidedBetweenRounds() throws {
        func over(_ scores: [Int]) throws -> DominoState {
            var state = try strike("26", on: [("66", .right), ("63", .right)], options: .init(scoring: .ends))
            state.scores = scores
            return state
        }
        #expect(try over([100, 105]).winner == 1)
        #expect(try over([105, 105]).winner == nil && over([105, 105]).legalMoves == [.nextRound])
        #expect(try over([95, 90]).winner == nil)
        var playing = try DominoRules.newGame(options: .init(scoring: .ends), seed: 1)
        playing.scores = [120, 0]
        #expect(playing.winner == nil && !playing.legalMoves.isEmpty)
    }

    @Test func fiveDoublesAreDealtAgain() throws {
        func crowded(_ redeals: Bool) throws -> Int {
            try (0..<4000 as Range<UInt64>).count { seed in
                let state = try DominoRules.newGame(options: .init(redeals: redeals), seed: seed)
                return state.hands.contains { $0.count(where: \.isDouble) >= 5 }
            }
        }
        #expect(try crowded(false) > 5)
        #expect(try crowded(true) == 0)
    }
}
