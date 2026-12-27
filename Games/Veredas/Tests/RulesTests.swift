import SuiteCore
import SuiteTestSupport
import Testing
@testable import VeredasRules

typealias State = VeredasRules.State
typealias Options = VeredasOptions

let everyVariant: [Options] = [
    .classic, .light, .strict, Options(players: 3, flags: 5), Options(players: 5, length: .short, flags: 9),
    Options(players: 4, halvesSmallForests: true),
]

/// Quase sempre põe bandeirinha quando pode, para haver disputa.
func anyMove(_ state: State, _ random: inout SeededGenerator) -> VeredasMove? {
    let moves = VeredasRules.legalMoves(in: state)
    let claims = moves.filter { $0.claim != nil }
    return random.element(of: claims.isEmpty || random.chance(1, in: 3) ? moves : claims)
}

/// Uma mesa montada à mão, com jogadas forçadas.
final class Table {
    var table: VeredasTable
    init(_ options: Options = .classic) { table = VeredasTable(options: options) }

    func play(_ kind: Int, _ row: Int, _ column: Int, _ rotation: Int = 0, claim: Int? = nil,
                       by player: Int = 0) -> Bool {
        var next = table
        guard next.play(kind, VeredasMove(GridPoint(row, column), rotation: rotation, claim: claim), by: player)
        else { return false }
        table = next
        return true
    }
}

@Suite struct RulesTests {
    @Test func followsTheContract() throws {
        for (index, options) in everyVariant.enumerated() {
            for seed in 0..<4 as Range<UInt64> {
                try checkRules(VeredasRules.self, options: options, seed: seed + UInt64(index) * 100, choose: anyMove) {
                    state in
                    // Cada bandeirinha está na mão ou na mesa, e cada peça está em um lugar só.
                    for player in 0..<options.players {
                        #expect(state.table.flags[player] + state.land.owners.count { $0 == player } == options.flags)
                    }
                    #expect(state.land.tiles.count + state.remaining + state.discarded.count
                        + (state.current == nil ? 0 : 1) == options.tileCount + 1)
                }
            }
        }
    }

    /// Regiões, donos, bandeirinhas e pontos iguais aos do juiz que pinta a mesa, jogada por jogada.
    @Test(arguments: everyVariant) func agreesWithThePaintingJudge(options: Options) throws {
        for seed in 0..<8 as Range<UInt64> {
            var state = try VeredasRules.newGame(options: options, seed: seed)
            var judge = Judge(options: options)
            var random = SeededGenerator(seed: seed)
            while let kind = state.current, let move = anyMove(state, &random) {
                let accepted = judge.play(kind, move, by: state.turn)
                #expect(accepted)
                state = try #require(VeredasRules.applying(move, to: state))
                if state.current != nil {
                    try #require(state.table.scores == judge.scores)
                }
                try #require(state.table.flags == judge.hands)
            }
            judge.finish()
            #expect(state.table.scores == judge.scores)
        }
    }

    /// O que as regras recusam, o juiz também recusa, e vice-versa.
    @Test func claimsAreExactlyTheFreeRegions() throws {
        for seed in 0..<3 as Range<UInt64> {
            var state = try VeredasRules.newGame(options: Options(length: .short), seed: seed)
            var judge = Judge(options: state.options)
            var random = SeededGenerator(seed: seed)
            while let kind = state.current, let move = anyMove(state, &random) {
                for claim in Tile.all[kind].segments.indices {
                    var other = move
                    other.claim = claim
                    var copy = judge
                    let accepted = copy.play(kind, other, by: state.turn)
                    #expect(accepted == (VeredasRules.applying(other, to: state) != nil))
                }
                _ = judge.play(kind, move, by: state.turn)
                state = VeredasRules.applying(move, to: state)!
            }
        }
    }

    @Test func theSetIsWhatItSays() {
        #expect(Options(length: .short).tileCount == 48)
        #expect(Options(length: .long).tileCount == 84)
        #expect(Judge.drawings.count == Tile.all.count)
        for tile in Tile.all {
            #expect(tile.segments.allSatisfy { $0.landmark == .lookout || $0.edges != 0 || $0.halves != 0 })
        }
    }

    /// Só cabe onde todas as bordas combinam, e sempre encostada em outra peça.
    @Test func edgesMustMatch() {
        let table = Table()
        // A peça inicial tem mata ao norte e a leste, trilha ao sul e a oeste.
        #expect(!table.play(4, -1, 0))
        #expect(!table.play(4, 5, 5))
        #expect(!table.play(4, 0, 0))
        #expect(!table.play(4, 1, 0, 1))
        #expect(table.play(4, 1, 0))
    }

    /// Fechar com a própria bandeirinha posta agora pontua e a devolve; ela não serve para a mesma jogada.
    @Test func claimsBeforeScoring() {
        let table = Table(Options(flags: 5))
        // Beira de mata virada para baixo fecha só o norte da inicial; falta o leste.
        #expect(table.play(10, -1, 0, 2))
        #expect(table.table.scores == [0, 0])
        #expect(table.play(10, 0, 1, 3, claim: 0))
        #expect(table.table.scores == [6, 0])
        #expect(table.table.flags == [5, 5])
        #expect(table.table.events == [VeredasScore(landmark: .forest, points: 6, winners: [0],
                                                    segment: table.table.events[0].segment)])
    }

    @Test func smallForestsCanBeHalved() {
        for (halves, points) in [(false, 4), (true, 2)] {
            let table = Table(Options(halvesSmallForests: halves))
            #expect(table.play(4, 1, 0))
            // Trilha entrando na mata, com a mata para baixo, e uma beira que a fecha.
            #expect(table.play(15, 2, 0, 2))
            #expect(table.play(10, 3, 0, 0, claim: 0))
            #expect(table.table.scores[0] == points)
        }
    }

    @Test func nobodyClaimsWhatIsTaken() {
        let table = Table()
        #expect(table.play(10, -1, 0, 2, claim: 0, by: 0))
        // A mata do leste é a mesma da inicial.
        #expect(!table.play(10, 0, 1, 3, claim: 0, by: 1))
        #expect(table.play(10, 0, 1, 3, claim: nil, by: 1))
        #expect(table.table.scores == [6, 0])
    }

    /// Um mirante cercado vale nove, seja quem for que o cercou.
    @Test func surroundedLookoutScoresNine() throws {
        var state = State(table: VeredasTable(options: .light), bag: [], current: nil, turn: 0)
        var random = SeededGenerator(seed: 5)
        var found = false
        for seed in 0..<60 as Range<UInt64> where !found {
            state = try VeredasRules.newGame(options: .light, seed: seed)
            while let move = anyMove(state, &random) {
                state = VeredasRules.applying(move, to: state)!
                if state.current != nil, let event = state.table.events.first(where: { $0.landmark == .lookout }) {
                    #expect(event.points == 9)
                    found = true
                }
            }
        }
        #expect(found)
    }

    /// Peças que não cabem são raras com o nosso conjunto.
    @Test func fewTilesAreDiscarded() throws {
        var discarded = 0, games = 0
        for seed in 0..<40 as Range<UInt64> {
            var state = try VeredasRules.newGame(options: .classic, seed: seed)
            var random = SeededGenerator(seed: seed)
            while let move = anyMove(state, &random) { state = VeredasRules.applying(move, to: state)! }
            discarded += state.discarded.count
            games += 1
        }
        print("DESCARTES \(discarded) em \(games) partidas")
        #expect(discarded < games)
    }

    @Test func seedIsStableForever() throws {
        var state = try VeredasRules.newGame(options: .classic, seed: 2026)
        var random = SeededGenerator(seed: 1)
        while let move = anyMove(state, &random) { state = VeredasRules.applying(move, to: state)! }
        #expect(state.table.scores == [18, 36])
        #expect(state.land.tiles.last == .init(point: GridPoint(4, 4), kind: 18, rotation: 3))
    }
}
