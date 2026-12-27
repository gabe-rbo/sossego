import Foundation
import SuiteCore
import SuiteTestSupport
import Testing

/// Nim de brinquedo: tire de 1 a 3 palitos; quem tira o último vence.
enum Nim: MultiplayerRules {
    struct State: Codable, Equatable, Sendable { var sticks: Int; var turn: Int }
    static let rulesVersion = 1
    static let defaultOptions = 21
    static func newGame(options: Int, seed: UInt64) -> State { State(sticks: options, turn: 0) }
    static func applying(_ move: Int, to state: State) -> State? {
        guard (1...3).contains(move), move <= state.sticks else { return nil }
        return State(sticks: state.sticks - move, turn: 1 - state.turn)
    }
    static func status(of state: State) -> GameStatus {
        state.sticks == 0 ? .finished(.won(by: [Seat(1 - state.turn)])) : .playing
    }
    static func seatToMove(in state: State) -> Seat? { state.sticks == 0 ? nil : Seat(state.turn) }
    static func observation(of state: State, for seat: Seat) -> Int { state.sticks }
}

@Suite struct GeneratorTests {
    /// Primeira saída publicada do xoshiro256** quando o estado é 1, 2, 3, 4.
    @Test func matchesReferenceImplementation() throws {
        let json = #"{"s0":1,"s1":2,"s2":3,"s3":4}"#
        var generator = try JSONDecoder().decode(SeededGenerator.self, from: Data(json.utf8))
        let expected: [UInt64] = [11520, 0, 1_509_978_240, 1_215_971_899_390_074_240]
        #expect(expected.map { _ in generator.next() } == expected)
    }

    @Test func boundedIntegersAreUniform() {
        var generator = SeededGenerator(seed: 1)
        var counts = [Int](repeating: 0, count: 7)
        for _ in 0..<70_000 { counts[generator.int(below: 7)] += 1 }
        // Qui-quadrado com 6 graus de liberdade; 33 equivale a p < 0,00002.
        let chi = counts.reduce(0.0) { $0 + pow(Double($1) - 10_000, 2) / 10_000 }
        #expect(chi < 33)
    }

    @Test func shuffleReachesEveryPermutationEvenly() {
        var generator = SeededGenerator(seed: 2)
        var counts: [[Int]: Int] = [:]
        for _ in 0..<24_000 { counts[generator.shuffled(0..<4), default: 0] += 1 }
        #expect(counts.count == 24)
        let chi = counts.values.reduce(0.0) { $0 + pow(Double($1) - 1000, 2) / 1000 }
        #expect(chi < 65) // 23 graus de liberdade, p < 0,00001
    }
}

@Suite struct MatchTests {
    @Test func rulesContractHolds() throws {
        for seed in 0..<20 {
            try checkRules(Nim.self, seed: UInt64(seed), choose: { state, random in
                state.sticks == 0 ? nil : 1 + random.int(below: min(3, state.sticks))
            })
        }
    }

    /// O monte mostra uma carta ao comprar; o computador mostra a dele ao jogar.
    private enum Deck: GameRules {
        enum Move: Codable, Sendable { case draw, arrange }
        static let rulesVersion = 1
        static let defaultOptions = 0
        static func newGame(options: Int, seed: UInt64) -> Int { 0 }
        static func applying(_ move: Move, to state: Int) -> Int? { state + 1 }
        static func status(of state: Int) -> GameStatus { .playing }
        static func reveals(_ move: Move, from old: Int, to new: Int) -> Bool { move == .draw }
    }

    @Test func undoStopsWhereSomethingHiddenWasRevealed() throws {
        var match = try Match<Deck>(options: 0, seed: 0)
        match.play(.arrange)
        #expect(match.canUndo && match.canRestart)
        match.play(.draw)
        #expect(!match.canUndo && !match.canRestart)
        match.play(.arrange)
        match.play(.arrange)
        let undid = [match.undo(), match.undo(), match.undo()]
        #expect(undid == [true, true, false] && match.state == 2)
        // Vale também depois de salvar e abrir, e para a resposta de um adversário.
        var restored = try Match<Deck>(decoding: match.encoded(game: "monte"), game: "monte")
        #expect(!restored.canUndo && restored.canRedo)
        restored.play(.arrange)
        restored.play(.draw, by: .computer)
        #expect(!restored.canUndo)
    }

    @Test func undoSkipsComputerReplies() throws {
        var match = try Match<Nim>(options: 21, seed: 0)
        match.play(1, by: .computer)
        #expect(!match.canUndo)
        match.play(2, by: .human)
        match.play(3, by: .computer)
        #expect(match.state.sticks == 15)
        let undid = match.undo()
        #expect(undid)
        #expect(match.state.sticks == 20)
        #expect(!match.canUndo)
        let redid = match.redo()
        #expect(redid)
        #expect(match.state.sticks == 15)
        #expect(!match.canRedo)
    }

    @Test func undoTakesOneHumanMoveAtATime() throws {
        var match = try Match<Nim>(options: 21, seed: 0)
        match.play(1)
        match.play(1)
        match.undo()
        #expect(match.state.sticks == 20)
        match.redo()
        #expect(match.state.sticks == 19)
        match.undo()
        match.play(3)
        #expect(!match.canRedo)
        #expect(match.state.sticks == 17)
    }

    @Test func illegalMovesChangeNothing() throws {
        var match = try Match<Nim>(options: 2, seed: 0)
        let accepted = match.play(3)
        #expect(!accepted)
        #expect(match.entries.isEmpty && match.state.sticks == 2)
    }

    @Test func finishedGamesOnlyAcceptUndo() throws {
        var match = try Match<Nim>(options: 3, seed: 0)
        match.play(3)
        let accepted = match.play(0)
        #expect(!accepted && match.status.isFinished)
        match.undo()
        #expect(match.status == .playing)
    }

    @Test func damagedOrForeignSavesAreRejected() throws {
        var match = try Match<Nim>(options: 21, seed: 0)
        match.play(3)
        let data = try match.encoded(game: "nim")
        #expect(throws: SaveDecodingError.incompatible) { try Match<Nim>(decoding: data, game: "outro") }
        #expect(throws: (any Error).self) { try Match<Nim>(decoding: data.dropLast(4), game: "nim") }
        let forged = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"move\":3", with: "\"move\":9")
        #expect(throws: SaveDecodingError.illegalHistory) { try Match<Nim>(decoding: Data(forged.utf8), game: "nim") }
    }

    @Test func storeWritesReadsAndLists() throws {
        let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: store.directory) }
        #expect(store.savedGames().isEmpty && store.read("a") == nil)
        try store.write(Data("1".utf8), for: "a")
        #expect(store.read("a") == Data("1".utf8))
        #expect(store.savedGames() == ["a"])
        store.remove("a")
        #expect(store.savedGames().isEmpty)
    }
}

@Suite struct GridTests {
    @Test func pathsAreConnectedAndEndWhereAsked() {
        let size = GridSize(rows: 7, columns: 7)
        for a in size.points {
            #expect(a.path(to: a).isEmpty)
            for b in size.points where a != b {
                let path = a.path(to: b)
                #expect(path.last == b && path.count == max(abs(a.row - b.row), abs(a.column - b.column)))
                for (p, q) in zip([a] + path, path) { #expect(max(abs(p.row - q.row), abs(p.column - q.column)) == 1) }
            }
        }
    }
}
