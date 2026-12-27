import Foundation
@testable import RoomCore
import SuiteCore
@testable import SuiteUI
import Testing

/// Três lugares compram cartas numeradas de um monte escondido; a cada seis compras há uma pausa. Quem olha é o lugar 0.
enum Draw: RoomRules {
    struct State: Codable, Equatable, Sendable {
        var pile: [Int]
        var hands: [[Int]]
        var turn = 0
        var isPaused = false
        var pauses = 0
    }
    enum Move: Codable, Equatable, Sendable { case draw, goOn }
    static let rulesVersion = 1
    static let defaultOptions = 3
    static func newGame(options: Int, seed: UInt64) -> State {
        var random = SeededGenerator(seed: seed)
        return State(pile: random.shuffled(Array(0..<12)), hands: .init(repeating: [], count: options))
    }
    static func applying(_ move: Move, to state: State) -> State? {
        var next = state
        switch move {
        case .goOn:
            guard state.isPaused else { return nil }
            next.isPaused = false
        case .draw:
            guard !state.isPaused, !state.pile.isEmpty else { return nil }
            next.hands[state.turn].append(next.pile.removeLast())
            next.turn = (state.turn + 1) % state.hands.count
            if next.pile.count == 6 { next.isPaused = true; next.pauses += 1 }
        }
        return next
    }
    static func status(of state: State) -> GameStatus { state.pile.isEmpty ? .finished(.draw) : .playing }
    static func seatToMove(in state: State) -> Seat? {
        state.pile.isEmpty ? nil : state.isPaused ? Seat(0) : Seat(state.turn)
    }
    static func observation(of state: State, for seat: Seat) -> Int { state.hands[seat.index].count }
    static func seatCount(_ options: Int) -> Int { options }
    static func roomOptions(_ options: Int) -> Int { options }
    static func isIntermission(_ state: State) -> Bool { state.isPaused }
    static func view(of state: State, for seat: Seat) -> State {
        var view = state
        // Só para o teste: -1 é uma carta escondida.
        view.pile = state.pile.map { _ in -1 }
        view.hands = state.hands.indices.map { $0 == seat.index ? state.hands[$0] : state.hands[$0].map { _ in -1 } }
            .rotated(from: seat.index)
        view.turn = (state.turn - seat.index + state.hands.count) % state.hands.count
        return view
    }
}

private struct Drawer: ComputerPlayer {
    typealias Rules = Draw
    func chooseMove(from observation: Int, seat: Seat, random: inout SeededGenerator) throws -> Draw.Move { .draw }
}

@MainActor @Suite(.serialized) struct RoomSessionTests {
    let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    let host = HostRoom(name: "Davi", game: "monte", rulesVersion: 1, seatCount: 3)

    private func session() -> GameSession<Draw> {
        GameSession(game: "monte", store: store, computer: .players(pause: .milliseconds(1)) { _, options in
            Dictionary(uniqueKeysWithValues: (1..<options).map { (Seat($0), Drawer()) })
        })
    }

    private func guest(_ name: String) -> GuestRoom {
        GuestRoom(name: name, patience: .seconds(5)) { [host] in
            let (a, b) = MemoryLink.pair()
            host.accept(a)
            return b
        }
    }

    private func wait(_ location: SourceLocation = #_sourceLocation, _ condition: () -> Bool) async {
        for _ in 0..<1000 where !condition() { try? await Task.sleep(for: .milliseconds(3)) }
        #expect(condition(), sourceLocation: location)
    }

    @Test func twoPeopleAndTheComputerPlayToTheEnd() async throws {
        defer { RoomCenter.shared.leave() }
        // Uma partida local em andamento, que a sala não pode tocar.
        let mine = session()
        mine.open()
        await wait { mine.acceptsInput }
        mine.play(.draw)
        await wait { mine.acceptsInput && mine.state?.hands[2].count == 1 }
        let local = mine.state
        mine.flush()
        let saved = try #require(store.read("monte"))

        let ana = guest("Ana")
        await wait { host.guestCount == 1 && ana.info != nil }
        host.swapSeats(1, 2)
        RoomCenter.shared.setHost(host)
        mine.startRoom(host, options: 3)
        await wait { mine.isMyTurn && ana.table != nil }
        #expect(RoomNames.name(0) == "Davi" && RoomNames.name(1) == nil && RoomNames.name(2) == "Ana")

        // Este Mac faz os dois papéis; a sala da convidada entra sem passar pelo `RoomCenter`.
        let hers = GameSession<Draw>(game: "monte", store: SaveStore(directory: store.directory.appending(path: "ana")))
        hers.join(ana)
        RoomCenter.shared.onEnd = { mine.endRoom() }
        await wait { hers.match != nil }
        #expect(!hers.acceptsInput && !hers.play(.draw))

        for round in 1...4 {
            await wait { mine.acceptsInput }
            if mine.state?.isPaused == true {
                // A pausa espera as duas pessoas.
                await wait { hers.acceptsInput }
                #expect(mine.play(.goOn) && !mine.acceptsInput && mine.isWaitingToGoOn)
                await wait { RoomCenter.shared.waitingFor == ["Ana"] }
                #expect(mine.state?.isPaused == true)
                #expect(hers.play(.goOn))
                await wait { mine.acceptsInput }
            }
            #expect(mine.play(.draw))
            await wait { hers.acceptsInput }
            #expect(hers.play(.draw))
            // Só as cartas dela chegam ao Mac dela.
            await wait { hers.state?.hands[0].count == round }
            #expect(hers.state?.hands[0].contains(-1) == false)
            #expect(hers.state?.hands[1...].joined().allSatisfy { $0 == -1 } == true)
            #expect(hers.state?.pile.allSatisfy { $0 == -1 } == true)
        }
        await wait { mine.status.isFinished && hers.status.isFinished }
        #expect(mine.table?.state.hands[2] == hers.state?.hands[0] && mine.match?.seed == hers.match?.seed)
        #expect(!mine.canUndo && !mine.canRestart && !hers.canUndo)
        mine.flush()
        #expect(store.read("monte") == saved && mine.match?.seed != mine.table?.seed)

        // "Jogar de novo" vale para todos.
        mine.newGame()
        await wait { hers.match?.cursor == 0 && mine.match?.cursor == 0 }

        RoomCenter.shared.leave()
        await wait { mine.acceptsInput && ana.isOver }
        #expect(mine.room == nil && mine.state == local && mine.canUndo)
    }

    @Test func theComputerTakesOverAndPeopleComeBack() async throws {
        defer { RoomCenter.shared.leave() }
        let mine = session()
        mine.open()
        await wait { mine.acceptsInput }
        let (ana, bia) = (guest("Ana"), guest("Bia"))
        await wait { host.guestCount == 2 }
        RoomCenter.shared.setHost(host)
        mine.startRoom(host, options: 3)
        await wait { mine.acceptsInput }
        // Não cabem três pessoas em dois lugares.
        mine.newGame(options: 2)
        #expect(mine.failure != nil && mine.table != nil)
        mine.play(.draw)
        #expect(mine.state?.turn == 1 && !mine.isThinking)
        host.info.seats[1].map { host.remove($0.id) }
        await wait { mine.state?.turn == 2 }
        #expect(mine.state?.hands[1].count == 1)
        bia.leave()
        await wait { mine.acceptsInput && mine.state?.hands[2].count == 1 }
        // Quem chega no meio recebe a partida inteira, vista do lugar que assumiu.
        let caio = guest("Caio")
        await wait { caio.table?.steps.count == 4 && caio.table?.names == ["Caio", nil, "Davi"] }
        #expect(caio.table?.cursor == 3 && ana.isOver)
    }

    @Test func whoOnlyJoinedKeepsNoGameWhenTheRoomEnds() async throws {
        defer { RoomCenter.shared.leave() }
        let mine = session(), ana = guest("Ana")
        await wait { host.guestCount == 1 && ana.info != nil }
        mine.startRoom(host, options: 3)
        await wait { ana.table != nil }
        RoomCenter.shared.join(ana)
        let hersStore = SaveStore(directory: store.directory.appending(path: "ana"))
        let hers = GameSession<Draw>(game: "monte", store: hersStore)
        hers.open()
        await wait { hers.match != nil }
        host.close()
        await wait { hers.room == nil }
        #expect(RoomCenter.shared.notice?.isEmpty == false && hers.match == nil && !hers.isPreparing)
        hers.close()
        #expect(hersStore.read("monte") == nil)
    }

    @Test func whoLeavesTheRoomKeepsNoGameEither() async throws {
        defer { RoomCenter.shared.leave() }
        let mine = session(), ana = guest("Ana")
        await wait { host.guestCount == 1 && ana.info != nil }
        mine.startRoom(host, options: 3)
        await wait { ana.table != nil }
        RoomCenter.shared.join(ana)
        let hersStore = SaveStore(directory: store.directory.appending(path: "saiu"))
        let hers = GameSession<Draw>(game: "monte", store: hersStore)
        hers.open()
        await wait { hers.match != nil }
        RoomCenter.shared.leave()
        #expect(hers.room == nil && hers.match == nil && !hers.isPreparing)
        hers.close()
        #expect(hersStore.read("monte") == nil)
    }

    @Test func givingUpWhileARoomOpensClosesIt() async throws {
        let center = RoomCenter.shared
        defer { center.leave() }
        func open() -> Task<HostRoom, any Error> {
            Task { try await center.host(name: "Davi", game: "monte", rulesVersion: 1, seatCount: 2) }
        }
        // Fechar o jogo desiste da sala que estava abrindo.
        let mine = session()
        mine.open()
        let first = open()
        await wait { center.opening == "monte" }
        mine.close()
        #expect(center.opening == nil)
        await #expect(throws: CancellationError.self) { try await first.value }
        #expect(!center.isActive)
        // Quem entrou em outra sala nesse meio-tempo continua nela.
        let second = open()
        await wait { center.opening == "monte" }
        let ana = guest("Ana")
        center.join(ana)
        await #expect(throws: CancellationError.self) { try await second.value }
        #expect(center.guest === ana && center.host == nil)
        // Sair do jogo com a sala aberta, antes de começar, também a encerra.
        _ = try await open().value
        #expect(center.host != nil && center.opening == nil)
        let again = session()
        again.open()
        again.close()
        #expect(!center.isActive)
    }
}
