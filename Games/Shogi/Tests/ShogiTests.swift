import SearchKit
import SuiteCore
import SuiteTestSupport
import Testing
@testable import ShogiRules

private func options(_ handicap: ShogiRules.Handicap = .none, _ change: (inout ShogiRules.Options) -> Void = { _ in }) -> ShogiRules.Options {
    var options = ShogiRules.Options()
    (options.opponent, options.handicap) = (.person, handicap)
    change(&options)
    return options
}

private func state(_ sfen: String, _ options: ShogiRules.Options = options()) -> ShogiState {
    ShogiState(position: ShogiPosition(sfen: sfen)!, options: options)
}

private func play(_ moves: String, from state: ShogiState) throws -> ShogiState {
    try moves.split(separator: " ").reduce(state) { state, text in
        let move = try #require(ShogiMove(String(text)))
        return try #require(state.applying(move), "\(text) em \(state.position.sfen)")
    }
}

/// Um gerador lento e independente, casa por casa, para conferir o das tabelas.
private struct SlowShogi {
    let position: ShogiPosition

    private func targets(_ piece: ShogiPiece, _ from: ShogiSquare, _ at: (Int, Int) -> ShogiPiece?) -> [(Int, Int)] {
        let up = piece.color == .black ? -1 : 1
        let gold = [(up, -1), (up, 0), (up, 1), (0, -1), (0, 1), (-up, 0)]
        let straight = [(1, 0), (-1, 0), (0, 1), (0, -1)], diagonal = [(1, 1), (1, -1), (-1, 1), (-1, -1)]
        let (steps, slides): ([(Int, Int)], [(Int, Int)]) = switch piece.kind {
        case .pawn: ([(up, 0)], [])
        case .lance: ([], [(up, 0)])
        case .knight: ([(2 * up, 1), (2 * up, -1)], [])
        case .silver: (diagonal + [(up, 0)], [])
        case .gold, .tokin, .promotedLance, .promotedKnight, .promotedSilver: (gold, [])
        case .bishop: ([], diagonal)
        case .rook: ([], straight)
        case .king: (straight + diagonal, [])
        case .horse: (straight, diagonal)
        case .dragon: (diagonal, straight)
        }
        func isInside(_ row: Int, _ column: Int) -> Bool { (0..<9).contains(row) && (0..<9).contains(column) }
        var result = steps.map { (from.row + $0.0, from.column + $0.1) }.filter { isInside($0.0, $0.1) && at($0.0, $0.1)?.color != piece.color }
        for (row, column) in slides {
            var place = (from.row + row, from.column + column)
            while isInside(place.0, place.1) {
                let other = at(place.0, place.1)
                if other?.color != piece.color { result.append(place) }
                if other != nil { break }
                place = (place.0 + row, place.1 + column)
            }
        }
        return result
    }

    private func isAttacked(_ color: ShogiColor, _ board: [ShogiPiece?]) -> Bool {
        let king = board.firstIndex(of: ShogiPiece(.king, color))!
        return board.indices.contains { square in
            guard let piece = board[square], piece.color != color else { return false }
            return targets(piece, ShogiSquare(index: square)) { board[$0 * 9 + $1] }.contains { $0.0 * 9 + $0.1 == king }
        }
    }

    func moves(checkingPawnMate: Bool = true) -> Set<ShogiMove> {
        let side = position.side, board = ShogiSquare.all.map(position.piece(at:))
        var result: Set<ShogiMove> = []
        func isDead(_ kind: ShogiKind, _ row: Int) -> Bool {
            let left = side == .black ? row : 8 - row
            return kind == .pawn || kind == .lance ? left == 0 : kind == .knight ? left <= 1 : false
        }
        func isZone(_ row: Int) -> Bool { side == .black ? row <= 2 : row >= 6 }
        for (square, piece) in position.placed where piece.color == side {
            for (row, column) in targets(piece, square, { board[$0 * 9 + $1] }) {
                var next = board
                next[square.index] = nil
                next[row * 9 + column] = piece
                guard !isAttacked(side, next) else { continue }
                let to = ShogiSquare(row: row, column: column)
                if piece.kind.promoted != nil, isZone(row) || isZone(square.row) { result.insert(ShogiMove(from: square, to: to, promotes: true)) }
                if !isDead(piece.kind, row) { result.insert(ShogiMove(from: square, to: to)) }
            }
        }
        for kind in ShogiKind.droppable where position.hand(side, kind) > 0 {
            for square in ShogiSquare.all where board[square.index] == nil && !isDead(kind, square.row) {
                if kind == .pawn, (0..<9).contains(where: { board[$0 * 9 + square.column] == ShogiPiece(.pawn, side) }) { continue }
                var next = board
                next[square.index] = ShogiPiece(kind, side)
                guard !isAttacked(side, next) else { continue }
                if kind == .pawn, checkingPawnMate, isAttacked(side.opposite, next),
                   SlowShogi(position: position.applying(ShogiMove(drop: kind, to: square))).moves(checkingPawnMate: false).isEmpty { continue }
                result.insert(ShogiMove(drop: kind, to: square))
            }
        }
        return result
    }
}

@Suite struct ShogiRulesTests {
    private func count(_ position: ShogiPosition, _ depth: Int) -> Int {
        let moves = position.legalMoves
        return depth == 1 ? moves.count : moves.reduce(0) { $0 + count(position.applying($1), depth - 1) }
    }

    /// Contagens publicadas para a posição inicial e a posição com mais lances que se conhece.
    @Test func moveCountsMatchKnownValues() throws {
        let start = try ShogiRules.newGame(options: options(), seed: 1).position
        #expect((1...4).map { count(start, $0) } == [30, 900, 25_470, 719_731])
        #expect(ShogiPosition(sfen: "R8/2K1S1SSk/4B4/9/9/9/9/9/1L1L1L3 b RBGSNLP3g3n17p")!.legalMoves.count == 593)
    }

    @Test(arguments: ShogiRules.Handicap.allCases) func generatorMatchesASlowOne(_ handicap: ShogiRules.Handicap) throws {
        for seed in 0..<6 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            var state = try ShogiRules.newGame(options: options(handicap), seed: seed)
            for _ in 0..<120 where state.ending == nil {
                let moves = state.position.legalMoves
                #expect(moves.count == Set(moves).count)
                try #require(Set(moves) == SlowShogi(position: state.position).moves(), "\(state.position.sfen)")
                state = state.playing(moves[random.int(below: moves.count)])
                // A posição montada lance a lance é a mesma lida do texto.
                #expect(ShogiPosition(sfen: state.position.sfen)?.key == state.position.key)
            }
        }
    }

    @Test(arguments: ShogiRules.Handicap.allCases) func rulesHold(_ handicap: ShogiRules.Handicap) throws {
        for seed in 0..<2 as Range<UInt64> {
            try checkRules(ShogiRules.self, options: options(handicap), seed: seed, maxMoves: 200,
                           choose: { state, random in random.element(of: state.legalMoves) })
        }
    }

    @Test(arguments: 1...4 as ClosedRange<UInt64>) func eachPersonSeesTheirOwnSide(_ seed: UInt64) throws {
        try checkRoom(ShogiRules.self, options: options(seed % 2 == 0 ? .bishop : .none), seed: seed, rotates: false, maxMoves: 80,
                      choose: { state, random in random.element(of: state.legalMoves) },
                      inspect: { table, seat, view in
                          #expect(view.humanColor.seat == seat && view.position == table.position)
                      })
    }

    // MARK: Mão e promoção

    @Test func capturedPiecesGoToTheHandUnpromoted() throws {
        let end = try play("7g7f 3c3d 8h2b+ 3a2b", from: ShogiRules.newGame(options: options(), seed: 1))
        #expect(end.position.hand(.black, .bishop) == 1 && end.position.hand(.white, .bishop) == 1)
        let drop = try play("B*4e", from: end)
        #expect(drop.position.hand(.black, .bishop) == 0 && drop.position.piece(at: ShogiMove("B*4e")!.to) == ShogiPiece(.bishop, .black))
    }

    @Test func promotionIsForcedOnlyWhenStuck() {
        let position = ShogiPosition(sfen: "4k4/P8/2SL5/9/9/9/9/9/4K4 b - 1")!
        func ways(_ move: String) -> [Bool] {
            let move = ShogiMove(move)!
            return position.legalMoves.filter { $0.from == move.from && $0.to == move.to }.map(\.promotes).sorted { !$0 && $1 }
        }
        #expect(ways("9b9a") == [true] && ways("6c6a") == [true])
        #expect(ways("6c6b") == [false, true] && ways("7c8b") == [false, true])
        let jumps = ShogiPosition(sfen: "4k4/9/9/2N6/9/9/9/9/4K4 b - 1")!.legalMoves.filter { $0.from?.name == "7d" }
        #expect(jumps.count == 2 && jumps.allSatisfy(\.promotes))
        // Sair do campo também permite; ouro e rei nunca são promovidos.
        #expect(ways("7c6d") == [false, true])
        #expect(ShogiKind.gold.promoted == nil && ShogiKind.king.promoted == nil)
    }

    @Test func dropsHaveLimits() {
        let position = ShogiPosition(sfen: "4k4/9/9/9/9/9/P8/9/4K4 b PLN 1")!
        let drops = position.legalMoves.filter { $0.drop != nil }
        func rows(_ kind: ShogiKind) -> Int { drops.filter { $0.drop == kind }.map(\.to.row).min()! }
        #expect(rows(.pawn) == 1 && rows(.lance) == 1 && rows(.knight) == 2)
        #expect(!drops.contains { $0.drop == .pawn && $0.to.column == 0 })
        // Com o peão da coluna já promovido, pode.
        let promoted = ShogiPosition(sfen: "4k4/9/9/9/9/9/+P8/9/4K4 b P 1")!
        #expect(promoted.legalMoves.contains(ShogiMove("P*9e")!))
    }

    @Test func aDroppedPawnCannotMate() throws {
        // O rei no canto, preso pelas próprias peças, com o peão defendido pelo ouro.
        let corner = state("6snk/6g1l/6GG1/9/9/9/9/9/K8 b P 1")
        let mating = ShogiPosition(sfen: "7nk/7l1/7GG/9/9/9/9/9/K8 b P 1")!
        #expect(!mating.legalMoves.contains(ShogiMove("P*1b")!))
        #expect(!SlowShogi(position: mating).moves().contains(ShogiMove("P*1b")!))
        // Um xeque de peão com saída vale, e o mesmo mate com um peão que já estava no tabuleiro também.
        #expect(ShogiPosition(sfen: "4k4/9/9/9/9/9/9/9/4K4 b P 1")!.legalMoves.contains(ShogiMove("P*5b")!))
        #expect(corner.ending == nil)
        let pushed = try play("1c1b", from: state("7nk/7l1/7GP/9/9/9/9/9/K8 b - 1"))
        #expect(pushed.ending == .mate(winner: .black))
    }

    // MARK: Fim

    @Test func mateAndNoMoves() throws {
        let mate = try play("G*5b", from: state("4k4/9/4P4/9/9/9/9/9/4K4 b G 1"))
        #expect(mate.ending == .mate(winner: .black) && mate.legalMoves.isEmpty)
        #expect(ShogiRules.status(of: mate) == .finished(.won(by: [Seat(0)])) && ShogiRules.seatToMove(in: mate) == nil)
        // Rei no canto sem xeque e sem lance: perde.
        let stuck = state("8k/6G2/7S1/9/9/9/9/9/K8 w - 1")
        #expect(!stuck.position.isInCheck && stuck.ending == .mate(winner: .black))
    }

    @Test func fourthRepetitionIsADraw() throws {
        var game = try ShogiRules.newGame(options: options(), seed: 1)
        for round in 1...3 {
            #expect(game.ending == nil, "volta \(round)")
            game = try play("2h3h 8b7b 3h2h 7b8b", from: game)
        }
        #expect(game.ending == .repetition && ShogiRules.status(of: game) == .finished(.draw))
    }

    @Test func onlyChecksLose() throws {
        // A torre persegue o rei de um lado para o outro.
        var game = state("4k4/9/9/9/9/9/9/5R3/K8 b - 1")
        for _ in 0..<3 where game.ending == nil { game = try play("4h5h 5a4a 5h4h 4a5a", from: game) }
        #expect(game.ending != nil)
        #expect(game.ending?.winner == .white)
        // As mesmas idas e vindas sem xeque são empate.
        var quiet = state("4k4/9/9/9/9/9/9/7R1/K8 b - 1")
        for _ in 0..<3 where quiet.ending == nil { quiet = try play("2h3h 5a4a 3h2h 4a5a", from: quiet) }
        #expect(quiet.ending == .repetition)
    }

    @Test func enteringKing() {
        // Dez peças e 28 pontos para quem joga para cima; 27 bastam para o outro lado.
        let camp = "+R+R+B+B1K3/PPPPPP3/9/9/9/9/9/9/4k4 b "
        #expect(state(camp + "2P 1").ending == .entry(winner: .black))
        #expect(state(camp + "P 1").ending == nil)
        #expect(state(camp + "2P 1", options { $0.countsEntry = false }).ending == nil)
        let mirrored = "4K4/9/9/9/9/9/9/3pppppp/3k1+b+b+r+r w "
        #expect(state(mirrored + "p 1").ending == .entry(winner: .white))
        #expect(state(mirrored + "- 1").ending == nil)
        // Com nove peças lá dentro, não basta ter pontos.
        #expect(state("+R+R+B+B1K3/PPPPP4/9/9/9/9/9/9/4k4 b 9P 1").ending == nil)
    }

    // MARK: Vantagem e notação

    @Test func handicapsRemoveTheRightPieces() throws {
        let counts = try ShogiRules.Handicap.allCases.map { handicap -> Int in
            let game = try ShogiRules.newGame(options: options(handicap), seed: 1)
            #expect(game.position.side == (handicap == .none ? .black : .white))
            let own = game.position.placed.filter { $0.piece.color == .black }
            #expect(own.count == 20)
            return 20 - game.position.placed.count { $0.piece.color == .white }
        }
        #expect(counts == [0, 1, 1, 1, 2, 2, 4, 6, 8, 10])
        // A lança que sai é a da esquerda de quem dá, na coluna 1.
        let lance = try ShogiRules.newGame(options: options(.lance), seed: 1).position
        #expect(lance.piece(at: ShogiMove("P*1a")!.to) == nil && lance.piece(at: ShogiMove("P*9a")!.to) == ShogiPiece(.lance, .white))
    }

    @Test func whoGivesTheHandicap() throws {
        for (side, color) in [(ShogiRules.SideChoice.first, ShogiColor.white), (.second, .black)] {
            let game = try ShogiRules.newGame(options: options(.rook) { ($0.opponent, $0.side) = (.computer(.casual), side) }, seed: 1)
            #expect(game.humanColor == color && game.giver == .white && game.computerSeat == color.opposite.seat)
        }
    }

    @Test func impossibleTextIsRefused() {
        let start = "lnsgkgsnl/1r5b1/ppppppppp/9/9/9/PPPPPPPPP/1B5R1/LNSGKGSNL"
        #expect(ShogiPosition(sfen: start + " b - 1")?.sfen == start + " b -")
        for bad in ["", start, start + " x -", "9/9/9/9/9/9/9/9/9 b -", "4k4/9/9/9/9/9/9/9/4K3 b -", "4k4/9/9/9/4P4/4P4/9/9/4K4 b -",
                    "P3k4/9/9/9/9/9/9/9/4K4 b -", "4k4/4R4/9/9/9/9/9/9/4K4 b -", "4k4/9/9/9/9/9/9/9/4K4 b 3R", "4k4/9/9/9/9/9/9/9/4K4 b 2"] {
            #expect(ShogiPosition(sfen: bad) == nil, "\(bad)")
        }
        for text in ["7g7f", "8h2b+", "P*5e"] { #expect(ShogiMove(text)?.description == text) }
        for text in ["7g", "0a1b", "K*5e", "P*5e+", "7j7f"] { #expect(ShogiMove(text) == nil) }
    }
}

@Suite struct ShogiComputerTests {
    private func computer(_ level: ComputerLevel) -> ShogiComputer {
        var computer = ShogiComputer(level: level, timeLimit: nil)
        // O Mestre joga aqui com uma fração do esforço de verdade.
        if level == .mestre { (computer.skill.nodes, computer.skill.mateNodes) = (40_000, 5000) }
        return computer
    }

    private func game(_ black: ShogiComputer, _ white: ShogiComputer, _ options: ShogiRules.Options = options(), seed: UInt64) throws -> ShogiState {
        var state = try ShogiRules.newGame(options: options, seed: seed), random = SeededGenerator(seed: seed ^ 7)
        while state.ending == nil {
            let side = state.position.side
            let move = try (side == .black ? black : white).chooseMove(from: state, seat: side.seat, random: &random)
            state = try #require(state.applying(move))
        }
        return state
    }

    @Test(arguments: zip(ComputerLevel.allCases.dropFirst().prefix(3), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        var points = 0.0
        for seed in 0..<8 as Range<UInt64> {
            let isBlack = seed % 2 == 0
            let end = try game(computer(isBlack ? stronger : weaker), computer(isBlack ? weaker : stronger), seed: seed)
            points += end.ending?.winner.map { ($0 == .black) == isBlack ? 1 : 0 } ?? 0.5
        }
        print("torneio: \(stronger.name) fez \(points) de 8 contra \(weaker.name)")
        #expect(points >= 6)
    }

    @Test func theMasterPlaysAWholeGame() throws {
        #expect(try game(computer(.mestre), computer(.casual), seed: 4).ending?.winner == .black)
    }

    @Test(arguments: ["4k4/9/4P4/9/9/9/9/9/4K4 b G 1", "7kl/5+P3/7+P1/9/9/9/9/9/K8 b R 1"])
    func playsMateInOne(_ sfen: String) throws {
        let position = ShogiPosition(sfen: sfen)!
        let move = try #require(try ShogiMate(limit: 20_000).find(position))
        #expect(!position.applying(move).hasMoves)
        var random = SeededGenerator(seed: 1)
        let end = try #require(state(sfen).applying(computer(.forte).chooseMove(from: state(sfen), seat: Seat(0), random: &random)))
        #expect(end.ending == .mate(winner: .black))
    }

    /// O mate mais curto só com xeques, até `limit` lances, sem nenhum atalho: o juiz de quem procura mate.
    private func plainMate(_ position: ShogiPosition, _ limit: Int) -> Int? {
        for length in stride(from: 1, through: limit, by: 2) {
            for move in position.legalMoves where isForced(position.applying(move), length - 1) { return length }
        }
        return nil
    }

    /// Está em xeque, e toda defesa leva a mate em até `length` lances.
    private func isForced(_ position: ShogiPosition, _ length: Int) -> Bool {
        guard position.isInCheck else { return false }
        let defences = position.legalMoves
        if defences.isEmpty { return true }
        guard length > 0 else { return false }
        return defences.allSatisfy { defence in
            let next = position.applying(defence)
            return next.legalMoves.contains { isForced(next.applying($0), length - 2) }
        }
    }

    /// Em partidas de verdade, acha todo mate de até três lances, e o que acha é mesmo mate, conferido pelo juiz.
    @Test func matesAreRealAndNoneIsMissed() throws {
        var found: [Int: Int] = [:], random = SeededGenerator(seed: 12)
        for seed in 0..<10 as Range<UInt64> {
            var table = try ShogiRules.newGame(options: options(), seed: seed)
            while table.ending == nil {
                let position = table.position, move = try ShogiMate(limit: 60_000).find(position)
                let shortest = plainMate(position, 3)
                #expect(shortest == nil || move != nil, "mate perdido em \(position.sfen)")
                if let move {
                    // Mates mais longos que cinco lances o juiz levaria tempo demais para conferir.
                    if let length = shortest ?? (isForced(position.applying(move), 4) ? 5 : nil) {
                        found[length, default: 0] += 1
                        #expect(isForced(position.applying(move), length - 1), "\(move) não é mate em \(position.sfen)")
                    } else {
                        found[7, default: 0] += 1
                    }
                }
                let side = table.position.side
                table = table.playing(try computer(side == .black ? .casual : .iniciante).chooseMove(from: table, seat: side.seat, random: &random))
            }
        }
        print("mates por tamanho: \(found.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" })")
        #expect(found[1, default: 0] > 0 && found[3, default: 0] > 0)
    }

    /// Quem procura mate não inventa: sem xeques, não acha nada.
    @Test func noFalseMates() throws {
        #expect(try ShogiMate(limit: 20_000).find(ShogiRules.newGame(options: options(), seed: 1).position) == nil)
        #expect(try ShogiMate(limit: 20_000).find(ShogiPosition(sfen: "4k4/9/9/9/9/9/9/9/4K4 b P 1")!) == nil)
    }

    @Test func takesAFreePiece() throws {
        // Uma torre ao alcance do peão, sem defesa.
        let table = state("4k4/9/9/4r4/4P4/9/9/9/4K4 b - 1")
        for level in [ComputerLevel.intermediario, .forte, .mestre] {
            var random = SeededGenerator(seed: 3)
            #expect(try computer(level).chooseMove(from: table, seat: Seat(0), random: &random) == ShogiMove("5e5d")!)
        }
    }
}
