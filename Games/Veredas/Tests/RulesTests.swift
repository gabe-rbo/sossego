import SuiteCore
import SuiteTestSupport
import Testing
@testable import VeredasRules

typealias State = VeredasRules.State
typealias Options = VeredasOptions

let everyVariant: [Options] = [
    .classic, .light, .strict, Options(players: 3, flags: 5), Options(players: 5, length: .short, flags: 9),
    Options(players: 4, halvesSmallForests: true), .complete, Options(hasRiver: true),
    Options(players: 3, flags: 5, hasHummingbird: true), Options(length: .short, hasExtraWoods: true),
    Options(players: 5, length: .short, flags: 5, scoresMeadows: false, scoresUnfinished: false,
            hasRiver: true, hasHummingbird: true, hasExtraWoods: true),
]

/// Quase sempre põe bandeirinha quando pode, para haver disputa.
func anyMove(_ state: State, _ random: inout SeededGenerator) -> VeredasMove? {
    let moves = VeredasRules.legalMoves(in: state)
    // Pousos são raros, então quase nunca se deixa um passar.
    let landings = moves.filter { $0.flight == .lands }
    if !landings.isEmpty, random.chance(3, in: 4) { return random.element(of: landings) }
    let claims = moves.filter { $0.claim != nil }
    return random.element(of: claims.isEmpty || random.chance(1, in: 3) ? moves : claims)
}

/// Uma mesa montada à mão, com jogadas forçadas.
final class Table {
    var table: VeredasTable
    init(_ options: Options = .classic) { table = VeredasTable(options: options) }

    func play(_ kind: Int, _ row: Int, _ column: Int, _ rotation: Int = 0, claim: Int? = nil,
              flight: VeredasMove.Flight? = nil, by player: Int = 0) -> Bool {
        var next = table
        guard next.play(kind, VeredasMove(GridPoint(row, column), rotation: rotation, claim: claim, flight: flight), by: player)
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
                        let perched = state.table.perch(of: player) == nil ? 0 : 1
                        #expect(state.table.flags[player] + state.land.owners.count { $0 == player } - perched == options.flags)
                        if let perch = state.table.perch(of: player) {
                            #expect(state.land.owner(tile: perch.tile, perch.segment) == player)
                            #expect(state.land.tiles[perch.tile].tile.segments[perch.segment].landmark.isNook)
                        }
                    }
                    for (index, placed) in state.land.tiles.enumerated() where placed.tile.hasGarden {
                        let owner = state.land.owner(tile: index, placed.tile.nook!)
                        #expect(owner == nil || state.table.perch(of: owner!)?.tile == index)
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
                try #require((0..<options.players).map { state.table.perch(of: $0) == nil } ==
                    (0..<options.players).map { judge.birds[$0] == nil })
            }
            judge.finish()
            #expect(state.table.scores == judge.scores)
        }
    }

    /// O que as regras recusam, o juiz também recusa, e vice-versa.
    @Test(arguments: [Options(length: .short), Options(length: .short, hasRiver: true, hasHummingbird: true)])
    func claimsAreExactlyTheFreeRegions(options: Options) throws {
        for seed in 0..<3 as Range<UInt64> {
            var state = try VeredasRules.newGame(options: options, seed: seed)
            var judge = Judge(options: state.options)
            var random = SeededGenerator(seed: seed)
            while let kind = state.current, let move = anyMove(state, &random) {
                let listed = VeredasRules.legalMoves(in: state)
                var others = Tile.all[kind].segments.indices.flatMap { claim in
                    [nil, .lands].map { VeredasMove(move.point, rotation: move.rotation, claim: claim, flight: $0) }
                }
                others.append(VeredasMove(move.point, rotation: move.rotation, flight: .returns))
                for other in others {
                    var copy = judge
                    let accepted = copy.play(kind, other, by: state.turn)
                    #expect(accepted == (VeredasRules.applying(other, to: state) != nil))
                    #expect(accepted == listed.contains(other))
                }
                _ = judge.play(kind, move, by: state.turn)
                state = VeredasRules.applying(move, to: state)!
            }
        }
    }

    @Test func theSetIsWhatItSays() {
        #expect(Options(length: .short).tileCount == 48)
        #expect(Options(length: .long).tileCount == 84)
        // Os jardins entram no lugar de peças iguais. O rio soma onze ao saco, além da nascente.
        for (length, base, woods) in [(Options.Length.short, 48, 2), (.long, 84, 3)] {
            #expect(Options(length: length, hasHummingbird: true).tileCount == base)
            #expect(Options(length: length, hasRiver: true).tileCount == base + 11)
            #expect(Options(length: length, hasRiver: true, hasHummingbird: true, hasExtraWoods: true).tileCount
                == base + 11 + woods)
        }
        for kind in Tile.all.indices {
            #expect(Options(length: .short, hasHummingbird: true).count(of: kind) >= 0 && Options.complete.count(of: kind) >= 0)
            guard let plain = Tile.all[kind].replaces.map({ Tile.all[$0] }) else { continue }
            #expect(plain.edges == Tile.all[kind].edges && plain.river == Tile.all[kind].river)
            #expect(plain.segments == Tile.all[kind].segments.filter { $0.landmark != .garden })
        }
        #expect(Tile.all[Tile.spring].river.nonzeroBitCount == 1 && Options.complete.count(of: Tile.spring) == 0)
        #expect(Judge.drawings.count == Tile.all.count)
        for tile in Tile.all {
            #expect(tile.segments.allSatisfy { $0.landmark.isNook || $0.edges != 0 || $0.halves != 0 })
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

    /// O rio sai inteiro antes do resto, sem descartar nada: cada peça continua a anterior, a água nunca vira duas vezes
    /// seguidas para o mesmo lado, e a lagoa o termina.
    @Test func theRiverAlwaysReachesTheLake() throws {
        for seed in 0..<300 as Range<UInt64> {
            let options = seed % 2 == 0 ? Options.complete : Options(players: 3, length: .short, hasRiver: true)
            var state = try VeredasRules.newGame(options: options, seed: seed)
            var random = SeededGenerator(seed: seed)
            for _ in 0..<11 {
                let kind = try #require(state.current)
                #expect(state.land.mouth != nil && Tile.all[kind].river != 0)
                let move = try #require(anyMove(state, &random))
                state = try #require(VeredasRules.applying(move, to: state))
            }
            #expect(state.discarded.isEmpty && state.land.mouth == nil)
            let kind = try #require(state.current)
            #expect(Tile.all[kind].river == 0)
            let path = state.land.tiles.map(\.point)
            var steps: [GridPoint] = []
            for (a, b) in zip(path, path.dropFirst()) { steps.append(GridPoint(b.row - a.row, b.column - a.column)) }
            #expect(steps.allSatisfy { abs($0.row) + abs($0.column) == 1 })
            // Curvas alternadas só deixam a água correr em duas direções.
            #expect(Set(steps).count <= 2 && Set(path).count == 12)
            #expect(state.land.tiles.last?.kind == 42)
        }
    }

    /// Uma nascente que corre para o sul e uma curva: a próxima curva só pode virar para o outro lado.
    @Test func bendsAlternate() {
        let table = Table(Options(hasRiver: true))
        // Fora da boca do rio, nada feito.
        #expect(!table.play(44, 0, 1) && !table.play(43, -1, 0))
        #expect(!table.play(4, 1, 0))
        // A curva sem giro liga o sul ao oeste; com meia-volta, o norte ao leste.
        #expect(table.play(44, 1, 0, 2))
        #expect(table.play(43, 1, 1, 1))
        // Chegando pelo oeste, sair pelo norte repetiria a curva para a esquerda.
        #expect(!table.play(44, 1, 2, 1))
        #expect(table.play(44, 1, 2, 0))
        #expect(table.play(42, 2, 2, 0))
        #expect(table.table.land.mouth == nil)
    }

    /// Chamado de volta, o beija-flor vale as peças em volta e a dele, contando a que acabou de entrar.
    @Test func theBirdComesBackForItsPoints() {
        let table = Table(Options(flags: 5, hasHummingbird: true))
        #expect(!table.play(36, 1, 0, flight: .returns))
        // Bandeirinha não fica em jardim.
        let garden = Tile.all[36].nook!
        #expect(!table.play(36, 1, 0, claim: garden))
        #expect(!table.play(36, 1, 0, claim: 0, flight: .lands))
        #expect(table.play(36, 1, 0, claim: garden, flight: .lands))
        #expect(table.table.flags == [5, 5] && !table.table.hasBirdInHand(0) && table.table.hasBirdInHand(1))
        // Só há um, e o de um não atende ao outro.
        #expect(!table.play(36, 2, 0, claim: garden, flight: .lands))
        #expect(!table.play(4, 2, 0, flight: .returns, by: 1))
        #expect(!table.play(4, 2, 0, claim: 0, flight: .returns))
        #expect(table.table.birdPoints(of: 0, placingAt: GridPoint(2, 0)) == 3)
        #expect(table.play(4, 2, 0, flight: .returns))
        #expect(table.table.scores == [3, 0] && table.table.hasBirdInHand(0) && table.table.flags == [5, 5])
        #expect(table.table.events.map(\.landmark) == [.garden] && table.table.points(of: 0, from: .garden) == 3)
    }

    /// Com a última vizinha no lugar, dá nove uma vez só, chamado ou não; e pousa mesmo sem bandeirinhas na mão.
    @Test func aSurroundedBirdScoresNineOnce() throws {
        var (called, waited, withoutFlags) = (0, 0, 0)
        for seed in 0..<200 as Range<UInt64> {
            var state = try VeredasRules.newGame(options: Options(flags: 5, hasHummingbird: true), seed: seed)
            var random = SeededGenerator(seed: seed)
            // Quem pousa espera até o fim, para haver jardins cercados.
            func patient(_ state: State) -> VeredasMove? {
                let moves = VeredasRules.legalMoves(in: state).filter { $0.flight != .returns }
                let landings = moves.filter { $0.flight == .lands }, claims = moves.filter { $0.claim != nil }
                return random.element(of: landings.isEmpty ? claims.isEmpty ? moves : claims : landings)
            }
            while let move = patient(state) {
                let player = state.turn, table = state.table
                if move.flight == .lands, table.flags[player] == 0 { withoutFlags += 1 }
                if table.birdPoints(of: player, placingAt: move.point) == 9 {
                    for flight in [nil, VeredasMove.Flight.returns] {
                        let plain = VeredasMove(move.point, rotation: move.rotation, flight: flight)
                        let next = try #require(VeredasRules.applying(plain, to: state))
                        guard next.current != nil else { continue }
                        let spots = next.table.events.filter {
                            $0.landmark.isNook && $0.winners == [player] && $0.segment == table.perches[player]
                        }
                        #expect(spots.map(\.points) == [9])
                        #expect(next.table.hasBirdInHand(player) && next.table.flags[player] >= table.flags[player])
                        if flight == nil { waited += 1 } else { called += 1 }
                    }
                }
                state = VeredasRules.applying(move, to: state)!
            }
        }
        #expect(called > 0 && waited > 0 && withoutFlags > 0, "\(called) \(waited) \(withoutFlags)")
    }

    /// Peças que não cabem são raras com o nosso conjunto.
    @Test(arguments: [Options.classic, .complete]) func fewTilesAreDiscarded(options: Options) throws {
        var discarded = 0, games = 0
        for seed in 0..<40 as Range<UInt64> {
            var state = try VeredasRules.newGame(options: options, seed: seed)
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
