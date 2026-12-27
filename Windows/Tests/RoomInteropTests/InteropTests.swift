#if canImport(Network)
@testable import AppleRoomCore
import Foundation
import Network
@testable import RoomCore
import Testing

// A conexão do Windows contra a do Mac, a de verdade, no mesmo computador. Falta aqui só a busca na rede.

private typealias Ours = RoomCore.NetworkLink
private typealias Theirs = AppleRoomCore.NetworkLink

@MainActor private func wait(_ condition: () -> Bool) async throws {
    for _ in 0..<2000 where !condition() { try await Task.sleep(for: .milliseconds(5)) }
    #expect(condition())
}

/// Os dois lados de uma conversa, já com quem ouve.
@MainActor private final class Talk {
    var atHost: [Data] = [], atGuest: [Data] = []
    var hostClosed = false, guestClosed = false
}

@MainActor private final class Box { var link: Theirs? }

@MainActor @Suite(.serialized) struct InteropTests {
    private let salt = Data(0..<16)
    private let messages = [Data([1]), Data(repeating: 7, count: 60_000), Data("olá".utf8)]

    private func listen(key: Data) async throws -> (NWListener, () -> Theirs?) {
        let listener = try NWListener(using: Theirs.parameters(key: key))
        let box = Box()
        listener.newConnectionHandler = { connection in
            MainActor.assumeIsolated {
                let link = Theirs(connection, limit: 1 << 20)
                Task { @MainActor in if (try? await link.open()) != nil { box.link = link } }
            }
        }
        listener.start(queue: .main)
        try await wait { listener.port != nil && listener.port != 0 }
        return (listener, { box.link })
    }

    private func enter(_ listener: NWListener, key: Data) async throws -> Ours {
        try await RoomCore.RoomFinder.open(.init(host: "127.0.0.1", port: listener.port!.rawValue), key: key)
    }

    @Test func theSameCodeGivesTheSameKey() {
        let ours = RoomCore.RoomCode("K7M2QX")!, theirs = AppleRoomCore.RoomCode("K7M2QX")!
        #expect(ours.key(salt: salt) == theirs.key(salt: salt))
    }

    @Test(arguments: [true, false]) func weEnterAMacRoom(hostLeaves: Bool) async throws {
        let key = Data(repeating: 9, count: 32)
        let (listener, accepted) = try await listen(key: key)
        defer { listener.cancel() }
        let guest = try await enter(listener, key: key)
        try await wait { accepted() != nil }
        let host = try #require(accepted()), talk = Talk()
        host.onMessage = { talk.atHost.append($0) }
        guest.onMessage = { talk.atGuest.append($0) }
        host.onClose = { talk.hostClosed = true }
        guest.onClose = { talk.guestClosed = true }
        for message in messages {
            guest.send(message)
            host.send(message)
        }
        // Fechar logo depois de mandar não pode perder nada.
        if hostLeaves { host.close() } else { guest.close() }
        try await wait { hostLeaves ? talk.guestClosed : talk.hostClosed }
        #expect((hostLeaves ? talk.atGuest : talk.atHost) == messages)
    }

    @Test func aMacEntersOurRoom() async throws {
        let key = Data(repeating: 9, count: 32), talk = Talk()
        let listener = try RoomCore.RoomListener(key: key, salt: salt)
        defer { listener.stop() }
        var host: Ours?
        listener.onLink = { link in
            host = link
            link.onMessage = { talk.atHost.append($0) }
            link.onClose = { talk.hostClosed = true }
        }
        let port = NWEndpoint.Port(rawValue: listener.port)!
        let guest = Theirs(NWConnection(host: "127.0.0.1", port: port, using: Theirs.parameters(key: key)), limit: 1 << 20)
        try await guest.open()
        guest.onMessage = { talk.atGuest.append($0) }
        try await wait { host != nil }
        for message in messages {
            guest.send(message)
            host?.send(message)
        }
        try await wait { talk.atHost == messages && talk.atGuest == messages }
        guest.close()
        try await wait { talk.hostClosed }
    }

    @Test func aWrongCodeOpensNothing() async throws {
        let key = Data(repeating: 9, count: 32), wrong = Data(repeating: 8, count: 32)
        let (macRoom, accepted) = try await listen(key: key)
        defer { macRoom.cancel() }
        await #expect(throws: Ours.Failure.self) { _ = try await enter(macRoom, key: wrong) }
        #expect(accepted() == nil)

        let ourRoom = try RoomCore.RoomListener(key: key, salt: salt)
        defer { ourRoom.stop() }
        var hasEntered = false
        ourRoom.onLink = { _ in hasEntered = true }
        let port = NWEndpoint.Port(rawValue: ourRoom.port)!
        let guest = Theirs(NWConnection(host: "127.0.0.1", port: port, using: Theirs.parameters(key: wrong)), limit: 1 << 20)
        await #expect(throws: Theirs.Failure.self) { try await guest.open() }
        #expect(!hasEntered)
    }
}
#endif
