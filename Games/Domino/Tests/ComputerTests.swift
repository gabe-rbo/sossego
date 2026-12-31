@testable import DominoRules
import SuiteCore
import Testing

/// Joga uma rodada com o nível dado em cada lugar.
private func playRound(
    _ options: DominoOptions, seed: UInt64, levels: [ComputerLevel], check: (DominoState) throws -> Void = { _ in }
) throws -> DominoState {
    var random = SeededGenerator(seed: seed &* 31 &+ 7)
    var state = try DominoRules.newGame(options: options, seed: seed)
    while state.phase == .play, let seat = DominoRules.seatToMove(in: state) {
        try check(state)
        let move = try DominoComputer(level: levels[seat.index]).chooseMove(
            from: DominoRules.observation(of: state, for: seat), seat: seat, random: &random)
        state = try #require(DominoRules.applying(move, to: state))
    }
    return state
}

@Suite struct ComputerTests {
    static let tables = [
        DominoOptions(), DominoOptions(table: .duel), DominoOptions(table: .duel, stock: .drawOne),
        DominoOptions(table: .duel, scoring: .pips, stock: .pass), DominoOptions(table: .solo),
        DominoOptions(scoring: .ends), DominoOptions(table: .solo, scoring: .ends, blockedTie: .lockerLoses),
        DominoOptions(table: .duel, scoring: .ends),
    ]

    /// O que se deduz dos passes nunca contradiz as mãos de verdade.
    @Test(arguments: tables)
    func deductionsAreTrue(_ options: DominoOptions) throws {
        var learned = 0
        for seed in 0..<60 as Range<UInt64> {
            _ = try playRound(options, seed: seed, levels: [.casual, .iniciante, .casual, .iniciante]) { state in
                for seat in 0..<options.seatCount {
                    let guess = DominoGuess(DominoRules.observation(of: state, for: Seat(seat)))
                    for other in 0..<options.seatCount where other != seat {
                        let hand = DominoWorld.mask(state.hands[other])
                        #expect(guess.impossible(for: other) & hand == 0)
                        #expect(guess.groups[other].reduce(0) { $0 + $1.count } == state.hands[other].count)
                        if guess.impossible(for: other) != 0 { learned += 1 }
                    }
                }
            }
        }
        #expect(learned > 100)
    }

    /// As mãos imaginadas têm o tamanho certo, usam só as peças escondidas e respeitam o que se deduziu.
    @Test(arguments: tables)
    func imaginedHandsFit(_ options: DominoOptions) throws {
        var random = SeededGenerator(seed: 5)
        for seed in 0..<20 as Range<UInt64> {
            _ = try playRound(options, seed: seed, levels: [.casual, .casual, .casual, .casual]) { state in
                let table = DominoRules.observation(of: state, for: Seat(0))
                let guess = DominoGuess(table)
                let deal = guess.deal(&random)
                #expect(deal.stock.count == table.stockCount)
                var all = DominoWorld.mask(deal.stock.map { DominoTile.all[$0] })
                for other in 1..<options.seatCount {
                    #expect(deal.hands[other].nonzeroBitCount == table.handCounts[other])
                    #expect(deal.hands[other] & guess.impossible(for: other) == 0)
                    #expect(all & deal.hands[other] == 0)
                    all |= deal.hands[other]
                }
                #expect(all.nonzeroBitCount == guess.hidden.count)
            }
        }
    }

    /// As contas do computador dão o mesmo resultado que as regras.
    @Test(arguments: tables + [DominoOptions(scoring: .pips, blockedCount: .player, blockedTie: .lockerLoses)])
    func worldAgreesWithTheRules(_ options: DominoOptions) throws {
        for seed in 0..<300 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            var state = try DominoRules.newGame(options: options, seed: seed)
            var world = DominoWorld(
                hands: .init(repeating: 0), stock: .init(repeating: 0), stockCount: state.stockCount,
                ends: (0, 0), turn: state.turn, rules: .init(options))
            for (seat, hand) in state.hands.enumerated() { world.hands[seat] = DominoWorld.mask(hand) }
            for (index, tile) in state.stock.enumerated() { world.stock[index] = UInt8(tile.index) }
            var ended: DominoWorld.Value?
            while state.phase == .play, let move = random.element(of: state.legalMoves) {
                switch move {
                case .play(let tile, let end):
                    if !state.line.isEmpty { #expect(world.drawIfNeeded() != 0) }
                    ended = world.play(.init(tile: tile.index, end: end), isOpening: state.line.isEmpty)
                case .pass:
                    #expect(world.drawIfNeeded() == 0)
                    world.turn = (world.turn + 1) % options.seatCount
                case .draw, .nextRound: break
                }
                state = try #require(DominoRules.applying(move, to: state))
            }
            // Um jogo que tranca na última compra acaba sem outra jogada.
            if let ended { #expect(state.scores.indices.map { Int(ended[$0]) } == state.scores) }
        }
    }

    /// Trocar as mãos escondidas não muda a jogada: o computador só recebe o que veria.
    @Test func neverSeesOtherHands() throws {
        var state = try DominoRules.newGame(options: .init(), seed: 12)
        for _ in 0..<6 { state = try #require(DominoRules.applying(state.legalMoves[0], to: state)) }
        var random = SeededGenerator(seed: 2)
        let seat = Seat(state.turn), table = DominoRules.observation(of: state, for: seat)
        let deal = DominoGuess(table).deal(&random)
        var other = state
        for index in 0..<4 where index != seat.index {
            other.hands[index] = DominoTile.all.filter { deal.hands[index] >> UInt32($0.index) & 1 == 1 }
        }
        #expect(other.hands != state.hands && table.legalMoves.count > 1)
        for level in ComputerLevel.allCases {
            let moves = try [state, other].map { state in
                var random = SeededGenerator(seed: 9)
                return try DominoComputer(level: level).chooseMove(
                    from: DominoRules.observation(of: state, for: seat), seat: seat, random: &random)
            }
            #expect(moves[0] == moves[1])
        }
    }

    /// Cada nível faz mais pontos que o anterior, com as mesmas peças dos dois lados.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let deals: UInt64 = stronger == .mestre ? 200 : 1500
        for options in [DominoOptions(), DominoOptions(table: .duel), DominoOptions(scoring: .ends)] {
            var points = 0
            for deal in 0..<deals {
                for strongTeam in 0...1 {
                    let levels = (0..<4).map { $0 % 2 == strongTeam ? stronger : weaker }
                    let scores = try playRound(options, seed: deal, levels: levels).scores
                    points += scores[strongTeam] - scores[1 - strongTeam]
                }
            }
            print("torneio \(options.table.name), \(options.scoring.name): \(stronger.name) fez \(points) pontos a mais que \(weaker.name) em \(deals * 2) rodadas")
            #expect(points > 0)
        }
    }

    /// Cada um por si, o mais forte sozinho contra três do nível de baixo, em cada um dos lugares.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThreeOfThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let deals: UInt64 = stronger == .mestre ? 150 : 1200
        for scoring in [DominoOptions.Scoring.strikes, .ends] {
            var points = 0
            for deal in 0..<deals {
                for place in 0..<4 {
                    let levels = (0..<4).map { $0 == place ? stronger : weaker }
                    let scores = try playRound(.init(table: .solo, scoring: scoring), seed: deal, levels: levels).scores
                    points += 4 * scores[place] - scores.reduce(0, +)
                }
            }
            print("torneio cada um por si, \(scoring.name): \(stronger.name) fez \(points / 3) pontos a mais que \(weaker.name) em \(deals * 4) rodadas")
            #expect(points > 0)
        }
    }
}
