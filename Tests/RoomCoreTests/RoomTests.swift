import Foundation
@testable import RoomCore
import Testing

@MainActor func eventually(_ condition: () -> Bool, _ location: SourceLocation = #_sourceLocation) async {
    for _ in 0..<1000 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
    #expect(condition(), sourceLocation: location)
}

@MainActor @Suite struct RoomTests {
    let host = HostRoom(name: "Davi", game: "conta", rulesVersion: 1, seatCount: 4)
    @MainActor final class Wire { var links: [MemoryLink] = []; var isDown = false }

    private func guest(_ name: String, _ wire: Wire = Wire(), patience: Duration = .seconds(5)) -> GuestRoom {
        GuestRoom(name: name, patience: patience) { [host] in
            if wire.isDown { throw RoomFinder.Failure.notFound }
            let (a, b) = MemoryLink.pair()
            wire.links = [a, b]
            host.accept(a)
            return b
        }
    }

    @Test func peopleTakeSeatsInOrderWithDistinctNames() async {
        let ana = guest("Ana")
        await eventually { ana.info?.seats[1]?.name == "Ana" }
        let other = guest("  Ana\n")
        await eventually { other.info?.seats[2]?.name == "Ana 2" && ana.info == other.info }
        host.swapSeats(1, 3)
        await eventually { ana.info?.seats.map { $0?.name } == ["Davi", nil, "Ana 2", "Ana"] }
        #expect(!host.setSeatCount(2) && host.setSeatCount(3) && host.info.seats.compactMap { $0 }.count == 3)
        let third = guest("Bia")
        await eventually { third.phase == .over(RoomRefusal.full.text) }
    }

    @Test func aDroppedGuestReturnsToTheSameSeat() async {
        let wire = Wire()
        let ana = guest("Ana", wire)
        var arrivals: [UUID] = []
        host.onArrival = { arrivals.append($0) }
        await eventually { ana.phase == .joined && ana.info != nil }
        wire.isDown = true
        wire.links[1].close()
        wire.links[0].close()
        // Fechar por aqui não avisa a própria ponta: imita a queda.
        wire.links[1].onClose?()
        wire.links[0].onClose?()
        await eventually { ana.phase == .reconnecting && host.info.seats[1]?.isConnected == false }
        wire.isDown = false
        await eventually { ana.phase == .joined && host.info.seats[1]?.isConnected == true }
        #expect(Set(arrivals).count == 1 && arrivals.count == 2)
    }

    /// Muitas ao mesmo tempo, para a ordem dos avisos variar.
    @Test(arguments: 1...24) func leavingRemovingAndClosing(_: Int) async {
        let (ana, bia, caio) = (guest("Ana"), guest("Bia"), guest("Caio"))
        await eventually { host.guestCount == 3 && caio.info?.seats.contains { $0 == nil } == false }
        ana.leave()
        await eventually { host.guestCount == 2 }
        #expect(ana.phase == .over(""))
        host.remove(host.info.seats.compactMap { $0 }.first { $0.name == "Bia" }!.id)
        await eventually { bia.phase == .over(RoomRefusal.removed.text) }
        host.close()
        await eventually { caio.isOver }
        let late = guest("Dora", patience: .milliseconds(100))
        await eventually { late.isOver }
    }

    @Test func tablesMergeAndMovesArrive() async throws {
        let ana = guest("Ana")
        await eventually { ana.info != nil }
        let person = try #require(host.info.seats[1]?.id)
        func update(_ cursor: Int, _ steps: [UInt8], options: Data? = nil) -> TableUpdate {
            TableUpdate(match: 5, cursor: cursor, options: options, steps: steps.map { .init(move: Data([$0]), isMine: false, state: Data([$0])) },
                        isYourTurn: true, names: [], waitingFor: [])
        }
        var moves: [Int] = []
        host.onMove = { _, match, cursor, move in if match == 5 { moves.append(cursor); #expect(move == Data([9])) } }
        host.send(update(1, [0, 1], options: Data()), to: person)
        host.send(update(2, [2]), to: person)
        // Um pedaço que não encaixa é ignorado.
        host.send(update(7, [3]), to: person)
        host.send(update(2, []), to: person)
        await eventually { ana.table?.cursor == 2 }
        #expect(ana.table?.steps.count == 3 && ana.table?.options != nil)
        ana.play(Data([9]))
        await eventually { moves == [2] }
    }

    @Test func aStrangerWithAnotherVersionIsRefused() async throws {
        let (a, b) = MemoryLink.pair()
        host.accept(a)
        var reply: HostMessage?
        b.onMessage = { reply = try? JSONDecoder().decode(HostMessage.self, from: $0) }
        b.send(try JSONEncoder().encode(GuestMessage.hello(version: 99, token: UUID(), name: "X")))
        await eventually { reply == .refused(.otherVersion) }
        #expect(host.guestCount == 0)
    }
}
