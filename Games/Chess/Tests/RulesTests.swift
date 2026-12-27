import ChessRules
import Foundation
import SuiteCore
import SuiteTestSupport
import Testing

func position(_ fen: String) throws -> ChessPosition { try #require(ChessPosition(fen: fen), "FEN inválido: \(fen)") }
func move(_ text: String) throws -> ChessMove { try #require(ChessMove(text), "Lance inválido: \(text)") }
func square(_ name: String) throws -> ChessSquare { try #require(ChessSquare(name)) }

/// Joga uma sequência de lances como "g1f3 g8f6", exigindo que todos sejam legais.
func play(_ line: String, from state: ChessState) throws -> ChessState {
    try line.split(separator: " ").reduce(state) { state, text in
        try #require(ChessRules.applying(try move(String(text)), to: state), "\(text) é ilegal em \(state.position.fen)")
    }
}

func isLegal(_ text: String, _ fen: String) throws -> Bool { try position(fen).isLegal(try move(text)) }

@Suite struct CastlingTests {
    @Test func bothSidesFromHome() throws {
        let start = try position("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
        #expect(start.applying(try move("e1g1"))?.fen == "r3k2r/8/8/8/8/8/8/R4RK1 b kq - 1 1")
        #expect(start.applying(try move("e1c1"))?.fen == "r3k2r/8/8/8/8/8/8/2KR3R b kq - 1 1")
        let black = try position("r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1")
        #expect(black.applying(try move("e8g8"))?.fen == "r4rk1/8/8/8/8/8/8/R3K2R w KQ - 1 2")
        #expect(black.applying(try move("e8c8"))?.fen == "2kr3r/8/8/8/8/8/8/R3K2R w KQ - 1 2")
    }

    @Test func notThroughCheck() throws {
        let fen = "4k3/8/8/8/8/5r2/8/R3K2R w KQ - 0 1"
        #expect(try !isLegal("e1g1", fen))
        #expect(try isLegal("e1c1", fen))
    }

    @Test func notOutOfCheck() throws {
        let fen = "3k4/8/8/8/8/4r3/8/R3K2R w KQ - 0 1"
        #expect(try !isLegal("e1g1", fen))
        #expect(try !isLegal("e1c1", fen))
    }

    @Test func notIntoCheck() throws {
        let fen = "4k3/8/8/8/8/6r1/8/R3K2R w KQ - 0 1"
        #expect(try !isLegal("e1g1", fen))
        #expect(try isLegal("e1c1", fen))
    }

    @Test func attackedRookOrKnightSquareDoesNotMatter() throws {
        #expect(try isLegal("e1c1", "4k3/8/8/8/8/1r6/8/R3K2R w KQ - 0 1"))
        #expect(try isLegal("e1c1", "4k3/8/8/8/8/r7/8/R3K2R w KQ - 0 1"))
        #expect(try isLegal("e1g1", "4k3/8/8/8/8/7r/8/R3K2R w KQ - 0 1"))
    }

    @Test func notThroughPieces() throws {
        let fen = "4k3/8/8/8/8/8/8/RN2K1NR w KQ - 0 1"
        #expect(try !isLegal("e1g1", fen))
        #expect(try !isLegal("e1c1", fen))
    }

    @Test func rightsAreLostForGood() throws {
        let start = ChessState(position: try position("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1"))
        let kingReturned = try play("e1e2 e8e7 e2e1 e7e8", from: start)
        #expect(kingReturned.position.fen == "r3k2r/8/8/8/8/8/8/R3K2R w - - 4 3")
        let rookReturned = try play("h1h2 a8a7 h2h1 a7a8", from: start)
        #expect(rookReturned.position.fen == "r3k2r/8/8/8/8/8/8/R3K2R w Qk - 4 3")
        // A torre capturada em casa também leva o direito.
        #expect(try play("h1h8", from: start).position.fen == "r3k2R/8/8/8/8/8/8/R3K3 b Qq - 0 1")
    }
}

@Suite struct PawnTests {
    @Test func enPassantOnlyRightAfterTheDoubleStep() throws {
        let start = ChessState(position: try position("4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1"))
        let ready = try play("d7d5", from: start)
        #expect(ready.position.enPassantSquare == ChessSquare("d6"))
        let taken = try play("e5d6", from: ready)
        #expect(taken.position.fen == "4k3/8/3P4/8/8/8/8/4K3 b - - 0 2")
        #expect(taken.captured == [ChessPiece(.pawn, .black)])
        #expect(ready.position.captureSquare(of: try move("e5d6")) == ChessSquare("d5"))
        let late = try play("e1e2 e8e7", from: ready)
        #expect(!late.position.isLegal(try move("e5d6")))
    }

    @Test func enPassantBlockedByHorizontalPin() throws {
        // Tirar os dois peões da quinta fileira abriria a torre sobre o rei.
        #expect(try !isLegal("e5d6", "8/8/8/K2pP2r/8/8/8/4k3 w - d6 0 1"))
        let start = ChessState(position: try position("8/3p4/8/K3P2r/8/8/8/4k3 b - - 0 1"))
        #expect(try play("d7d5", from: start).position.enPassantSquare == nil)
        #expect(try isLegal("e5d6", "8/8/K7/3pP2r/8/8/8/4k3 w - d6 0 1"))
    }

    @Test func enPassantBlockedByDiagonalPin() throws {
        #expect(try !isLegal("e5d6", "7k/6b1/8/3pP3/3K4/8/8/8 w - d6 0 1"))
        // Capturar ao longo da própria cravada é permitido.
        #expect(try isLegal("e5d6", "7k/2b5/8/3pP3/8/6K1/8/8 w - d6 0 1"))
    }

    @Test func enPassantCanAnswerCheck() throws {
        let checked = try position("8/8/8/2k5/3Pp3/8/8/4K3 b - d3 0 1")
        #expect(checked.isInCheck)
        #expect(checked.isLegal(try move("e4d3")))
    }

    @Test func promotionNeedsAPiece() throws {
        let start = try position("3n4/4P1k1/8/8/8/8/8/4K3 w - - 0 1")
        #expect(!start.isLegal(try move("e7e8")))
        #expect(start.needsPromotion(from: try square("e7"), to: try square("e8")))
        #expect(!start.needsPromotion(from: try square("e1"), to: try square("e2")))
        for piece in ["q", "r", "b", "n"] {
            #expect(start.isLegal(try move("e7e8\(piece)")))
            #expect(start.isLegal(try move("e7d8\(piece)")))
        }
        #expect(!start.isLegal(ChessMove(from: try square("e7"), to: try square("e8"), promotion: .king)))
        #expect(!start.isLegal(ChessMove(from: try square("e7"), to: try square("e8"), promotion: .pawn)))
        #expect(!start.isLegal(ChessMove(from: try square("e1"), to: try square("e2"), promotion: .queen)))
        #expect(start.applying(try move("e7e8n"))?.fen == "3nN3/6k1/8/8/8/8/8/4K3 b - - 0 1")
        #expect(start.applying(try move("e7e8n"))?.isInCheck == true)
    }
}

@Suite struct EndingTests {
    func ending(_ fen: String) throws -> ChessEnding? { ChessState(position: try position(fen)).ending }

    @Test func checkmate() throws {
        let state = try play("f2f3 e7e5 g2g4 d8h4", from: ChessState(position: .initial))
        #expect(state.ending == .checkmate(winner: .black))
        #expect(ChessRules.status(of: state) == .finished(.won(by: [Seat(1)])))
        #expect(ChessRules.seatToMove(in: state) == nil)
        #expect(state.legalMoves.isEmpty)
        #expect(try ending("6rk/5Npp/8/8/8/8/8/4K3 b - - 0 1") == .checkmate(winner: .white))
        // Xeque duplo: capturar uma das peças não basta.
        #expect(try ending("3rkr2/3p1p2/5N2/8/8/8/8/4R1K1 b - - 0 1") == .checkmate(winner: .white))
    }

    @Test func stalemate() throws {
        let state = ChessState(position: try position("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1"))
        #expect(state.ending == .stalemate)
        #expect(ChessRules.status(of: state) == .finished(.draw))
        // Uma peça cravada não salva do afogamento.
        #expect(try ending("k1b4R/8/1K6/8/8/6B1/8/8 b - - 0 1") == .stalemate)
    }

    @Test func threefoldRepetition() throws {
        let shuffle = "g1f3 g8f6 f3g1 f6g8"
        let twice = try play(shuffle, from: ChessState(position: .initial))
        #expect(twice.ending == nil)
        let almost = try play("g1f3 g8f6 f3g1", from: twice)
        #expect(almost.ending == nil)
        let thrice = try play("f6g8", from: almost)
        #expect(thrice.ending == .repetition)
        #expect(ChessRules.applying(try move("e2e4"), to: thrice) == nil)
    }

    @Test func repetitionDistinguishesCapturableEnPassant() throws {
        let kings = "e8e7 e1e2 e7e8 e2e1"
        // Logo após d4 a captura en passant era possível: aquela posição não conta.
        let real = try play("d2d4", from: ChessState(position: try position("4k3/8/8/8/4p3/8/3P4/4K3 w - - 0 1")))
        let twice = try play("\(kings) \(kings)", from: real)
        #expect(twice.ending == nil)
        #expect(try play("e8e7", from: twice).ending == .repetition)
        // Com o peão cravado a captura nunca foi possível: a posição conta desde o começo.
        let pinned = try play("d2d4", from: ChessState(position: try position("8/8/8/8/k3p2R/8/3P4/4K3 w - - 0 1")))
        let line = "a4a5 e1e2 a5a4 e2e1"
        #expect(try play("\(line) \(line)", from: pinned).ending == .repetition)
    }

    @Test func repetitionDistinguishesCastlingRights() throws {
        let start = ChessState(position: try position("r3k3/8/8/8/8/8/8/4K2R w K - 0 1"))
        let line = "h1h2 e8d8 h2h1 d8e8"
        let twice = try play("\(line) \(line)", from: start)
        #expect(twice.ending == nil)
        #expect(try play("h1h2", from: twice).ending == .repetition)
    }

    @Test func fiftyMoves() throws {
        let start = ChessState(position: try position("7k/8/5KQ1/8/8/8/p7/8 w - - 99 80"))
        #expect(try play("g6g5", from: start).ending == .fiftyMoves)
        // O mate no último lance vale, e a captura zera a contagem.
        #expect(try play("g6g7", from: start).ending == .checkmate(winner: .white))
        let capture = ChessState(position: try position("7k/8/5KQ1/8/6p1/8/p7/8 w - - 99 80"))
        #expect(try play("g6g4", from: capture).ending == nil)
        #expect(try play("a2a1q", from: ChessState(position: try position("7k/8/5K2/8/8/8/p7/6Q1 b - - 99 80"))).ending == nil)
    }

    @Test(arguments: [
        ("4k3/8/8/8/8/8/8/4K3 w - - 0 1", true),
        ("4k3/8/8/8/8/8/8/4KN2 w - - 0 1", true),
        ("4kb2/8/8/8/8/8/8/4K3 w - - 0 1", true),
        ("4kb2/8/8/8/8/8/8/2B1K3 w - - 0 1", true),
        ("2b1k3/8/8/8/8/8/8/2B1K3 w - - 0 1", false),
        ("4k3/8/8/8/8/8/8/3NKN2 w - - 0 1", false),
        ("4kn2/8/8/8/8/8/8/4KN2 w - - 0 1", false),
        ("4kb2/8/8/8/8/8/8/4KN2 w - - 0 1", false),
        ("4k3/8/8/8/8/8/P7/4K3 w - - 0 1", false),
        ("4k3/8/8/8/8/8/8/R3K3 w - - 0 1", false),
    ]) func insufficientMaterial(_ fen: String, _ isDraw: Bool) throws {
        #expect(try ending(fen) == (isDraw ? .insufficientMaterial : nil))
    }

    @Test func captureLeadsToInsufficientMaterial() throws {
        let state = ChessState(position: try position("4k3/8/8/8/8/8/4q3/4K3 w - - 0 1"))
        #expect(try play("e1e2", from: state).ending == .insufficientMaterial)
    }
}

@Suite struct NotationTests {
    @Test(arguments: [
        "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
        "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
        "rnbqkbnr/ppp1p1pp/8/3pPp2/8/8/PPPP1PPP/RNBQKBNR w KQkq f6 0 3",
        "r3k2r/8/8/8/8/8/8/R3K2R b Kq - 12 34",
        "8/8/8/2k5/3Pp3/8/8/4K3 b - d3 0 1",
        "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 99 120",
    ]) func fenRoundTrip(_ fen: String) throws {
        #expect(try position(fen).fen == fen)
    }

    @Test func fenIsNormalized() throws {
        // Sem captura legal, a casa de en passant some; direitos de roque impossíveis também.
        #expect(try position("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1").fen
            == "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1")
        #expect(try position("4k3/8/8/8/8/8/8/4K2R w KQkq -").fen == "4k3/8/8/8/8/8/8/4K2R w K - 0 1")
    }

    @Test(arguments: [
        "", "8/8/8/8/8/8/8/8 w - - 0 1", "4k3/8/8/8/8/8/8/4K3 x - - 0 1", "4k3/8/8/8/8/8/8 w - - 0 1",
        "4k3/8/8/8/8/8/8/4K4 w - - 0 1", "4k3/8/8/8/8/8/8/4KK2 w - - 0 1", "P3k3/8/8/8/8/8/8/4K3 w - - 0 1",
        "4k3/8/8/8/8/8/8/4R1K1 w - - 0 1", "4k3/8/8/8/8/8/8/4K3 w - - -1 1", "4k3/8/8/8/8/8/8/4K3 w - z9 0 1",
        "4k3/9/8/8/8/8/8/4K3 w - - 0 1", "QQQQkQQQ/QQQQ4/8/8/8/8/8/4K3 b - - 0 1",
    ]) func invalidFEN(_ fen: String) { #expect(ChessPosition(fen: fen) == nil) }

    @Test(arguments: [
        ("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "g1f3", "Cf3"),
        ("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "e2e4", "e4"),
        ("4k3/8/8/8/8/8/8/R4RK1 w - - 0 1", "a1d1", "Tad1"),
        ("4k3/8/8/R7/8/8/8/R5K1 w - - 0 1", "a1a3", "T1a3"),
        ("8/k7/8/8/4Q2Q/8/8/1K5Q w - - 0 1", "h4e1", "Dh4e1"),
        // O outro cavalo está cravado, então não há ambiguidade.
        ("4k3/8/8/8/1b6/2N5/8/4K1N1 w - - 0 1", "g1e2", "Ce2"),
        ("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1", "e5d6", "exd6"),
        ("3n4/4P1k1/8/8/8/8/8/4K3 w - - 0 1", "e7d8q", "exd8=D"),
        ("3n4/4P1k1/8/8/8/8/8/4K3 w - - 0 1", "e7e8n", "e8=C+"),
        ("4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1", "e1g1", "O-O"),
        ("3k4/8/8/8/8/8/8/R3K2R w KQ - 0 1", "e1c1", "O-O-O+"),
        ("7k/8/5KQ1/8/8/8/8/8 w - - 0 1", "g6g7", "Dg7#"),
        ("4k3/8/8/8/8/4p3/3K4/8 w - - 0 1", "d2e3", "Rxe3"),
        ("4k3/8/8/8/8/8/1b6/B3K2R w - - 0 1", "a1b2", "Bxb2"),
    ]) func san(_ fen: String, _ text: String, _ expected: String) throws {
        #expect(try position(fen).san(for: try move(text)) == expected)
    }

    @Test func sanOfIllegalMoveIsNil() throws { #expect(ChessPosition.initial.san(for: try move("e2e5")) == nil) }

    /// Em qualquer posição, lances diferentes têm notações diferentes.
    @Test func sanIsUnambiguous() throws {
        for row in PerftTests.table {
            let start = try position(row.fen)
            for first in start.legalMoves() {
                let next = try #require(start.applying(first))
                let names = next.legalMoves().compactMap(next.san(for:))
                #expect(names.count == next.legalMoves().count)
                #expect(Set(names).count == names.count, "\(next.fen)")
            }
        }
    }
}

@Suite struct MatchTests {
    @Test func randomGamesKeepTheContract() throws {
        var endings: [String: Int] = [:]
        for seed in UInt64(0)..<120 {
            let opponents = [ChessRules.Opponent.person] + ChessLevel.allCases.map { .computer($0) }
            let options = ChessRules.Options(
                opponent: opponents[Int(seed) % opponents.count],
                humanColor: ChessRules.ColorChoice.allCases[Int(seed) % 3])
            let match = try checkRules(
                ChessRules.self, options: options, seed: seed, maxMoves: 700,
                choose: { state, random in
                    // Só reis e peças demorariam demais; a preferência por capturas leva a finais variados.
                    let moves = state.legalMoves
                    let captures = moves.filter { state.position.captureSquare(of: $0) != nil }
                    return random.chance(1, in: 4) ? random.element(of: captures) ?? random.element(of: moves)
                        : random.element(of: moves)
                },
                invariant: { state in
                    let position = state.position
                    // Ler o FEN recalcula a chave do zero, o que confere a atualização incremental.
                    #expect(ChessPosition(fen: position.fen) == position)
                    #expect(position.pieces.count + state.captured.count == 32)
                    #expect((ChessRules.seatToMove(in: state) == nil) == (state.ending != nil))
                    #expect(state.legalMoves.isEmpty == (state.ending != nil))
                })
            let ending = try #require(match.state.ending)
            endings["\(ending)".prefix { $0 != "(" }.description, default: 0] += 1
            let saved = try JSONEncoder().encode(match.state)
            #expect(try JSONDecoder().decode(ChessState.self, from: saved) == match.state)
        }
        #expect(endings.count >= 3, "poucos finais diferentes: \(endings)")
        print("Finais das partidas ao acaso: \(endings)")
    }

    @Test func savedStateKeepsRepetitionHistory() throws {
        let state = try play("g1f3 g8f6 f3g1 f6g8 g1f3 g8f6 f3g1", from: ChessState(position: .initial))
        let restored = try JSONDecoder().decode(ChessState.self, from: try JSONEncoder().encode(state))
        #expect(restored == state)
        #expect(try play("f6g8", from: restored).ending == .repetition)
    }

    @Test func colorsAndSeats() throws {
        func state(_ opponent: ChessRules.Opponent, _ color: ChessRules.ColorChoice, _ seed: UInt64 = 1) throws -> ChessState {
            try ChessRules.newGame(options: .init(opponent: opponent, humanColor: color), seed: seed)
        }
        #expect(try state(.computer(.forte), .white).computerSeat == Seat(1))
        #expect(try state(.computer(.forte), .black).computerSeat == Seat(0))
        #expect(try state(.person, .black).computerSeat == nil)
        #expect(ChessRules.seatToMove(in: try state(.person, .white)) == Seat(0))
        let drawn = try (UInt64(0)..<40).map { try state(.computer(.casual), .random, $0).humanColor }
        #expect(Set(drawn).count == 2)
    }

    @Test func capturedPiecesAndBalance() throws {
        let state = try play("e2e4 d7d5 e4d5 d8d5 b1c3 d5g2 f1g2", from: ChessState(position: .initial))
        #expect(state.capturedPieces(of: .black).map(\.kind) == [.queen, .pawn])
        #expect(state.capturedPieces(of: .white).map(\.kind) == [.pawn, .pawn])
        #expect(state.position.materialBalance == 8)
    }

    @Test func squares() throws {
        #expect(ChessSquare.all.count == 64)
        for square in ChessSquare.all { #expect(ChessSquare(square.description) == square) }
        #expect(try square("e4") == ChessSquare(file: 4, rank: 3))
        #expect(try !square("a1").isLight)
        #expect(ChessSquare("i9") == nil)
        #expect(ChessPosition.initial.kingSquare(of: .black) == ChessSquare("e8"))
        #expect(ChessPosition.initial.legalMoves(from: try square("b1")).count == 2)
    }
}
