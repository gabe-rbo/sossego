import ChessRules
import SuiteCore
import Testing

private func analyze(
    _ state: ChessState, _ level: ChessLevel, nodes: Int, seed: UInt64 = 1
) throws -> ChessComputer.Analysis {
    var random = SeededGenerator(seed: seed)
    let observation = ChessRules.observation(of: state, for: state.position.sideToMove.seat)
    return try ChessComputer(level: level, limit: .nodes(nodes)).analyze(observation, random: &random)
}

private func matingMoves(_ position: ChessPosition) -> [ChessMove] {
    position.legalMoves().filter { move in
        guard let next = position.applying(move) else { return false }
        return next.isInCheck && next.legalMoves().isEmpty
    }
}

/// Verdadeiro se depois do lance toda resposta permite mate imediato (ou já é mate).
private func matesInTwo(_ position: ChessPosition, _ move: ChessMove) -> Bool {
    guard let next = position.applying(move) else { return false }
    let replies = next.legalMoves()
    return (next.isInCheck || !replies.isEmpty) && replies.allSatisfy { !matingMoves(next.applying($0)!).isEmpty }
}

@Suite struct ComputerTests {
    @Test(arguments: ChessLevel.allCases, [
        "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 20",
        "r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5Q2/PPPP1PPP/RNB1K1NR w KQkq - 0 20",
        "7k/5Q2/5K2/8/8/8/8/8 w - - 0 60",
        "1r4k1/8/8/8/8/8/r4PPP/6K1 b - - 0 30",
        "7k/P7/6K1/8/8/8/8/8 w - - 0 50",
    ]) func findsMateInOne(_ level: ChessLevel, _ fen: String) throws {
        let start = try position(fen)
        try #require(!matingMoves(start).isEmpty)
        for seed in UInt64(0)..<5 {
            let choice = try analyze(ChessState(position: start), level, nodes: 20_000, seed: seed)
            #expect(matingMoves(start).contains(choice.move), "\(choice.move)")
        }
    }

    @Test(arguments: [ChessLevel.forte, .mestre], [
        "kbK5/pp6/1P6/8/8/8/8/R7 w - - 0 1",
        "r2qkb1r/pp2nppp/3p4/2pNN1B1/2BnP3/3P4/PPP2PPP/R2bK2R w KQkq - 1 1",
        "6k1/pp4p1/2p5/2bp4/8/P5Pb/1P3rrP/2BRRN1K b - - 0 1",
        "7k/8/8/8/8/8/R7/1R2K3 w - - 0 1",
    ]) func findsMateInTwo(_ level: ChessLevel, _ fen: String) throws {
        let start = try position(fen)
        try #require(matingMoves(start).isEmpty)
        try #require(start.legalMoves().contains { matesInTwo(start, $0) }, "não há mate em dois")
        let choice = try analyze(ChessState(position: start), level, nodes: 200_000)
        #expect(matesInTwo(start, choice.move), "\(choice)")
        #expect(choice.score > 29_000)
    }

    @Test(arguments: ChessLevel.allCases) func neverStalematesWhenWinning(_ level: ChessLevel) throws {
        for fen in ["7k/8/6K1/8/8/8/8/4Q3 w - - 0 60", "k7/8/1K6/8/8/8/8/2Q5 w - - 0 60",
                    "7k/8/8/6K1/8/8/8/5Q2 w - - 0 60", "k7/2Q5/8/8/8/8/8/4K3 w - - 0 60",
                    "8/8/8/8/8/2k5/7q/K7 b - - 0 60", "7k/8/5K2/8/8/8/P7/6R1 w - - 0 60"] {
            let start = ChessState(position: try position(fen))
            for seed in UInt64(0)..<10 {
                let choice = try analyze(start, level, nodes: 5_000, seed: seed)
                let next = try #require(ChessRules.applying(choice.move, to: start))
                #expect(next.ending == nil || next.ending?.winner == start.position.sideToMove, "\(fen) \(choice.move)")
            }
        }
    }

    @Test(arguments: [
        "8/8/8/4k3/8/8/8/3QK3 w - - 0 1", "8/8/8/4k3/8/8/8/R3K3 w - - 0 1", "4k3/8/8/8/8/8/4P3/4K2R w K - 0 1",
    ]) func convertsWonEndings(_ fen: String) throws {
        var state = ChessState(position: try position(fen))
        while state.ending == nil {
            let choice = try analyze(state, .mestre, nodes: 60_000)
            state = try #require(ChessRules.applying(choice.move, to: state))
        }
        #expect(state.ending == .checkmate(winner: .white), "\(state.position.fen)")
    }

    /// Quem perde aceita a terceira repetição; quem ganha foge dela.
    @Test func understandsRepetition() throws {
        let line = "g1h1 g8h8 h1g1 h8g8 g1h1 g8h8 h1g1"
        let losing = try play(line, from: ChessState(position: try position("6k1/5ppp/8/8/8/8/1Q3PPP/6K1 w - - 0 20")))
        let repeating = try move("h8g8")
        for level in [ChessLevel.casual, .forte, .mestre] {
            let choice = try analyze(losing, level, nodes: 30_000)
            #expect(choice.move == repeating)
            #expect(choice.score == 0)
        }
        let winning = try play(line, from: ChessState(position: try position("6k1/1q3ppp/8/8/8/8/5PPP/6K1 w - - 0 20")))
        for level in ChessLevel.allCases {
            #expect(try analyze(winning, level, nodes: 30_000).move != repeating)
        }
    }

    /// No último lance antes do empate, quem ganha captura ou avança um peão.
    @Test func understandsFiftyMoves() throws {
        let start = ChessState(position: try position("4k3/8/8/8/8/8/P7/R3K3 w - - 99 90"))
        for level in ChessLevel.allCases {
            let choice = try analyze(start, level, nodes: 20_000)
            #expect(ChessRules.applying(choice.move, to: start)?.ending == nil, "\(choice.move)")
        }
    }

    @Test(arguments: ChessLevel.allCases, ChessLevel.allCases)
    func selfPlayIsLegal(_ white: ChessLevel, _ black: ChessLevel) throws {
        var state = ChessState(position: .initial)
        var random = SeededGenerator(seed: 7)
        var plies = 0
        while let seat = ChessRules.seatToMove(in: state), plies < 300 {
            let computer = ChessComputer(level: seat.index == 0 ? white : black, limit: .nodes(1_500))
            let move = try computer.chooseMove(
                from: ChessRules.observation(of: state, for: seat), seat: seat, random: &random)
            state = try #require(ChessRules.applying(move, to: state))
            plies += 1
        }
    }

    @Test(arguments: [1, 10, 500]) func tinyLimitsStillGiveAMove(_ nodes: Int) throws {
        for row in PerftTests.table {
            let start = try position(row.fen)
            for level in ChessLevel.allCases {
                #expect(start.isLegal(try analyze(ChessState(position: start), level, nodes: nodes).move))
            }
        }
    }

    @Test(arguments: ChessLevel.allCases) func sameInputSameMove(_ level: ChessLevel) throws {
        for row in PerftTests.table {
            let start = ChessState(position: try position(row.fen))
            #expect(try analyze(start, level, nodes: 40_000) == analyze(start, level, nodes: 40_000))
        }
    }

    @Test func variesOnlyBetweenGoodMoves() throws {
        let start = ChessState(position: .initial)
        for level in ChessLevel.allCases {
            let choices = try (UInt64(0)..<30).map { try analyze(start, level, nodes: 5_000, seed: $0).move }
            #expect(Set(choices).count > 1, "\(level) joga sempre a mesma abertura")
        }
        // Dama atacada: nenhum nível a deixa ser capturada.
        let attacked = ChessState(position: try position("6k1/5ppp/8/3p4/4Q3/8/5PPP/6K1 w - - 0 20"))
        for level in ChessLevel.allCases {
            for seed in UInt64(0)..<30 {
                let next = try #require(ChessRules.applying(try analyze(attacked, level, nodes: 5_000, seed: seed).move, to: attacked))
                #expect(!next.legalMoves.contains { next.position.captureSquare(of: $0).flatMap(next.position.piece(at:))?.kind == .queen })
            }
        }
    }

    @Test func gameOverThrows() throws {
        #expect(throws: ChessComputer.NoLegalMove.self) {
            try analyze(ChessState(position: try position("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")), .casual, nodes: 100)
        }
    }

    /// Trocar as cores e virar o tabuleiro não pode mudar a avaliação.
    @Test func evaluationIsSymmetric() throws {
        for row in PerftTests.table {
            let start = try position(row.fen)
            for position in [start] + start.legalMoves().compactMap(start.applying) {
                #expect(position.evaluation == (try mirrored(position)).evaluation, "\(position.fen)")
            }
        }
    }

    private func mirrored(_ p: ChessPosition) throws -> ChessPosition {
        func swapCase(_ text: some StringProtocol) -> String {
            String(text.map { Character($0.isUppercase ? $0.lowercased() : $0.uppercased()) })
        }
        let fields = p.fen.split(separator: " ")
        let board = fields[0].split(separator: "/").reversed().map(swapCase).joined(separator: "/")
        return try position("\(board) \(fields[1] == "w" ? "b" : "w") \(swapCase(fields[2])) - \(fields[4]) \(fields[5])")
    }
}

/// Medidas de relógio, uma de cada vez e com folga para uma máquina ocupada.
@Suite(.serialized) struct ComputerClockTests {
    private let middlegame = "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10"

    @Test func cancelsQuickly() async throws {
        let observation = ChessObservation(position: try position(middlegame))
        let clock = ContinuousClock()
        let search = Task.detached {
            #expect(throws: CancellationError.self) {
                var random = SeededGenerator(seed: 1)
                _ = try ChessComputer(level: .mestre, limit: .time(.seconds(30))).analyze(observation, random: &random)
            }
            // Vista aqui dentro: com a máquina cheia, este teste pode esperar segundos pela vez de continuar.
            return clock.now
        }
        try await Task.sleep(for: .milliseconds(150))
        let start = clock.now
        search.cancel()
        #expect(await search.value - start < .milliseconds(500))
    }

    @Test func respectsTheTimeLimit() throws {
        let observation = ChessObservation(position: try position(middlegame))
        var random = SeededGenerator(seed: 1)
        let clock = ContinuousClock()
        let start = clock.now
        _ = try ChessComputer(level: .mestre, limit: .time(.milliseconds(200))).analyze(observation, random: &random)
        #expect(clock.now - start < .milliseconds(700))
    }

    /// Cada nível vence o anterior em um pequeno torneio, com as cores alternadas.
    /// O Mestre joga aqui com muito menos esforço do que no app.
    @Test(arguments: zip(ChessLevel.allCases.dropFirst(), ChessLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ChessLevel, _ weaker: ChessLevel) throws {
        var score = 0.0
        let games = 8
        for game in 0..<games {
            let strongerColor: ChessColor = game % 2 == 0 ? .white : .black
            var state = try ChessRules.newGame(options: .init(opponent: .person), seed: UInt64(game))
            for ply in 0..<160 where state.ending == nil {
                let level = state.position.sideToMove == strongerColor ? stronger : weaker
                let choice = try analyze(state, level, nodes: 60_000, seed: UInt64(game * 1000 + ply))
                state = try #require(ChessRules.applying(choice.move, to: state))
            }
            // Partida longa demais: decide pelo material.
            let winner = state.ending.map(\.winner)
                ?? (state.position.materialBalance > 2 ? .white : state.position.materialBalance < -2 ? .black : nil)
            score += winner == nil ? 0.5 : winner == strongerColor ? 1 : 0
        }
        print("torneio: \(stronger.name) \(score) de \(games) contra \(weaker.name)")
        #expect(score > Double(games) / 2)
    }
}
