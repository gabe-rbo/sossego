import Foundation
import SuiteCore
import Testing
@_spi(Tuning) @testable import RincaoRules

/// Partidas do computador contra ele mesmo.
enum Arena {
    struct Report {
        var winner: Int?
        var turns = 0, offers = 0, trades = 0
    }

    static func play(_ options: Options, _ seats: [RincaoSkill], seed: UInt64) throws -> Report {
        var state = try RincaoRules.newGame(options: options, seed: seed)
        var random = SeededGenerator(seed: seed &* 31 &+ 7), report = Report()
        while let seat = RincaoRules.seatToMove(in: state), state.table.turns < 400 {
            let view = RincaoRules.observation(of: state, for: seat)
            let move = try RincaoComputer(skill: seats[seat.index]).chooseMove(from: view, seat: seat, random: &random)
            if case .offer = move { report.offers += 1 }
            if case .settle = move { report.trades += 1 }
            state = try #require(RincaoRules.applying(move, to: state), "ilegal: \(move)")
        }
        report.turns = state.table.turns
        if case .over(let winner) = state.table.phase { report.winner = winner }
        return report
    }
}

@Suite struct ComputerTests {
    /// Um lugar joga no nível de cima e os outros três no de baixo, trocando de lugar no mesmo mapa. O acaso daria 25%.
    /// O torneio maior, com o Mestre, fica fora dos testes: aqui só se confere que a escada não quebrou.
    @Test(arguments: [(ComputerLevel.iniciante, ComputerLevel.casual), (.casual, .intermediario), (.intermediario, .forte)])
    func eachLevelBeatsThePrevious(low: ComputerLevel, high: ComputerLevel) throws {
        var wins = 0
        let boards = low == .intermediario ? 40 : 15
        for game in 0..<(4 * boards) {
            var seats = Array(repeating: RincaoSkill.of(low), count: 4)
            seats[game % 4] = .of(high)
            if try Arena.play(Options(), seats, seed: UInt64(5000 + game / 4)).winner == game % 4 { wins += 1 }
        }
        print("# \(high) contra \(low): \(wins) de \(4 * boards)")
        #expect(Double(wins) > Double(boards) * 1.12)
    }

    /// Todas as variantes chegam ao fim, só com jogadas legais, e as trocas acontecem.
    @Test(arguments: everyVariant) func gamesEnd(options: Options) throws {
        var trades = 0
        for seed in 0..<4 {
            let report = try Arena.play(options, Array(repeating: .of(.forte), count: options.players), seed: UInt64(seed))
            #expect(report.winner != nil)
            trades += report.trades
        }
        // A dois, o que ajuda um atrapalha o outro na mesma medida: ninguém tem por que trocar.
        #expect(options.tradesWithPeople && options.players > 2 ? trades > 0 : trades == 0)
    }

    /// Muda tudo o que um lugar não vê e exige a mesma jogada.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 3), checked = 0
        let quick = RincaoComputer(level: .intermediario), player = RincaoComputer(level: level)
        for seed in 0..<3 {
            var state = try RincaoRules.newGame(options: Options(), seed: UInt64(seed))
            for step in 0..<220 {
                guard let seat = RincaoRules.seatToMove(in: state) else { break }
                let view = RincaoRules.observation(of: state, for: seat)
                if step % (level == .mestre ? 40 : 9) == 0 {
                    var other = state, first = SeededGenerator(seed: 9), second = first
                    other.deck.shuffle(using: &random)
                    _ = other.dice.next()
                    _ = other.theft.next()
                    // Junta a mão e as cartas dos outros e distribui de novo.
                    let others = state.table.seats.filter { $0 != seat.index }
                    var goods = others.flatMap { seat in Good.allCases.flatMap { Array(repeating: $0, count: state.hands[seat][$0]) } }
                    var cards = others.flatMap { seat in Card.allCases.flatMap { Array(repeating: $0, count: state.cards[seat][$0]) } }
                    goods.shuffle(using: &random)
                    cards.shuffle(using: &random)
                    for rival in others {
                        (other.hands[rival], other.cards[rival]) = (Goods(), Cards())
                        for _ in 0..<state.hands[rival].total { other.hands[rival][goods.removeLast()] += 1 }
                        for _ in 0..<state.cards[rival].total { other.cards[rival][cards.removeLast()] += 1 }
                        for watcher in others { other.estimates[watcher][rival] = .zero }
                    }
                    if state.lastTheft.map({ $0.by != seat.index && $0.from != seat.index }) ?? false { other.lastTheft = nil }
                    let fake = RincaoRules.observation(of: other, for: seat)
                    #expect(fake == view)
                    #expect(try player.chooseMove(from: view, seat: seat, random: &first) == player.chooseMove(from: fake, seat: seat, random: &second))
                    checked += 1
                }
                let move = try quick.chooseMove(from: view, seat: seat, random: &random)
                state = try #require(RincaoRules.applying(move, to: state))
            }
        }
        #expect(checked >= 15)
    }

    /// Os mundos imaginados combinam com tudo o que está à vista.
    @Test func imaginedWorldsFit() throws {
        var random = SeededGenerator(seed: 8)
        let player = RincaoComputer(level: .intermediario)
        for seed in 0..<4 {
            var state = try RincaoRules.newGame(options: Options(), seed: UInt64(seed))
            while let seat = RincaoRules.seatToMove(in: state) {
                let view = RincaoRules.observation(of: state, for: seat)
                let world = Dream.imagine(view, &random)
                #expect(world.hands[seat.index] == view.hand && world.cards[seat.index] == view.cards)
                #expect(world.hands.map(\.total) == view.table.handSizes && world.cards.map(\.total) == view.table.cardCounts)
                #expect(world.hands.reduce(view.table.bank, +) == Goods.each(Supply.bank))
                #expect(world.deck.count == view.table.deckCount)
                state = try #require(RincaoRules.applying(try player.chooseMove(from: view, seat: seat, random: &random), to: state))
            }
        }
    }

    // MARK: Bom senso

    @Test func takesTheWin() throws {
        for level in [ComputerLevel.intermediario, .forte, .mestre] {
            var scene = try Scene(Options(target: 7))
            for _ in 0..<4 { scene.hold(0, .feast) }
            scene.give(0, Price.town + Goods([.wood: 2]))
            var random = SeededGenerator(seed: 1)
            let move = try RincaoComputer(level: level).chooseMove(
                from: RincaoRules.observation(of: scene.state, for: Seat(0)), seat: Seat(0), random: &random)
            if case .upgrade = move {} else { Issue.record("\(level) não venceu: \(move)") }
        }
    }

    /// A mesma oferta generosa é aceita de quem está longe de vencer e recusada de quem fecharia a partida com ela.
    @Test func doesNotSellTheGame() throws {
        for (target, sells) in [(13, true), (7, false)] {
            var scene = try Scene(Options(players: 4, target: target))
            for corner in scene.state.table.townSpots(0) { scene.state.table.putTown(0, corner) }
            for _ in 0..<2 { scene.state.table.putRanch(0, scene.state.table.buildings.indices.first(where: scene.state.table.isOpen)!) }
            #expect(scene.state.table.points(0) == 6)
            scene.give(0, Goods([.corn: 2, .stone: 2, .wood: 2, .clay: 2]))
            scene.give(1, Goods([.stone: 1]))
            scene.play(.offer(Offer(give: Goods([.wood: 2, .clay: 2]), take: Goods([.stone: 1]))))
            var random = SeededGenerator(seed: 1)
            let move = try RincaoComputer(level: .forte).chooseMove(
                from: RincaoRules.observation(of: scene.state, for: Seat(1)), seat: Seat(1), random: &random)
            #expect((move == .reply(.yes)) == sells, "meta \(target): \(move)")
        }
    }

    @Test func cancellationStopsTheMaster() async throws {
        let state = try RincaoRules.newGame(options: Options(), seed: 2)
        let task = Task.detached { () -> Bool in
            while !Task.isCancelled { await Task.yield() }
            var random = SeededGenerator(seed: 1)
            let seat = RincaoRules.seatToMove(in: state)!
            do {
                _ = try RincaoComputer(level: .mestre).chooseMove(from: RincaoRules.observation(of: state, for: seat), seat: seat, random: &random)
                return false
            } catch { return error is CancellationError }
        }
        task.cancel()
        #expect(await task.value)
    }
}
