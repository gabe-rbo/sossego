import Foundation
@testable import RoomCore
import Testing

@MainActor @Suite(.serialized) struct NetworkTests {
    @Test func theCodeFindsTheRoomAndWrongCodesDoNot() async throws {
        let code = RoomCode.random(), salt = RoomCode.randomSalt()
        let start = ContinuousClock.now
        let listener = try RoomListener(key: code.key(salt: salt), salt: salt)
        print("chave:", ContinuousClock.now - start)
        defer { listener.stop() }
        var received: [Data] = []
        listener.onFailure = { print("anúncio:", $0) }
        var server: NetworkLink?
        listener.onLink = { link in
            // Um computador com dois endereços entra por ambos e desiste de um: só a conexão que fala é a dele.
            link.onMessage = {
                server = link
                received.append($0)
                link.send(Data("oi, \($0.count)".utf8))
            }
        }
        // Com o Mac sobrecarregado, o anúncio demora.
        _ = await listener.waitUntilAnnounced()
        let link = try await RoomFinder.connect(code: code)
        var replies: [Data] = []
        link.onMessage = { replies.append($0) }
        link.send(Data(repeating: 7, count: 60_000))
        link.send(Data([1]))
        try await wait { replies.count == 2 }
        #expect(received.map(\.count) == [60_000, 1])
        var closed = false
        link.onClose = { closed = true }
        server?.close()
        try await wait { closed }

        await #expect(throws: RoomFinder.Failure.notFound) {
            _ = try await RoomFinder.connect(code: .random(), timeout: .seconds(4))
        }
    }

    @Test func aRoomOpensOnlyWhenItCanBeFound() async throws {
        let host = try await HostRoom.open(name: "Davi", game: "conta", rulesVersion: 1, seatCount: 2)
        defer { host.close() }
        #expect(host.isAnnounced && host.failure == nil)
        let ana = GuestRoom(code: host.code, name: "Ana")
        defer { ana.leave() }
        try await wait { host.guestCount == 1 && ana.info != nil }
    }

    private func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<4000 where !condition() { try await Task.sleep(for: .milliseconds(5)) }
        #expect(condition())
    }
}

@Suite struct CodeTests {
    @Test func acceptsWhatPeopleType() {
        #expect(RoomCode(" k7m 2qx ")?.description == "K7M-2QX")
        #expect(RoomCode("K7M2Q") == nil)
        #expect(RoomCode.formatted("k7m2") == "K7M-2" && RoomCode.formatted("k7m") == "K7M")
        for _ in 0..<100 { let code = RoomCode.random(); #expect(RoomCode(code.description) == code) }
    }

    @Test func keysDependOnCodeAndRoom() {
        let (a, b) = (RoomCode("AAAAAA")!, RoomCode("AAAAAB")!)
        let salt = Data(repeating: 1, count: 16)
        #expect(a.key(salt: salt, rounds: 10) == a.key(salt: salt, rounds: 10))
        #expect(a.key(salt: salt, rounds: 10) != b.key(salt: salt, rounds: 10))
        #expect(a.key(salt: salt, rounds: 10) != a.key(salt: Data(repeating: 2, count: 16), rounds: 10))
    }
}
