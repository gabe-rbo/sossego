import Foundation
@testable import RoomCore
import Testing

// Estes valem também no Windows, onde a criptografia é outra. As respostas conhecidas são as publicadas nas normas.

private func bytes(_ hex: String) -> [UInt8] {
    let digits = hex.filter { !$0.isWhitespace }.map { UInt8($0.hexDigitValue!) }
    return stride(from: 0, to: digits.count, by: 2).map { digits[$0] << 4 | digits[$0 + 1] }
}

@Suite struct SecretsTests {
    @Test func matchesPublishedAnswers() {
        // FIPS 180-4, "abc".
        #expect(Secrets.sha256(Array("abc".utf8)) == bytes("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
        // RFC 4231, caso 2.
        #expect(Secrets.hmac(key: Array("Jefe".utf8), Array("what do ya want for nothing?".utf8))
            == bytes("5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"))
        // RFC 7914, seção 11, os primeiros 32 bytes.
        #expect(Secrets.stretch(Array("passwd".utf8), salt: Array("salt".utf8), rounds: 1)
            == bytes("55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc"))
        // Especificação do GCM, caso 2.
        let zeros = [UInt8](repeating: 0, count: 16)
        let sealed = Secrets.seal(zeros, key: zeros, nonce: [UInt8](repeating: 0, count: 12), extra: [])
        #expect(sealed == bytes("0388dace60b6a392f328c2b971b2fe78 ab6e47d42cec13bdf53a67b21257bddf"))
    }
}

@Suite struct SecureChannelTests {
    private let key = Data(repeating: 3, count: 32)

    /// Leva os bytes de um lado ao outro, em pedaços de até `size`, até ninguém ter mais nada a dizer.
    private func meet(_ guest: inout SecureChannel, _ host: inout SecureChannel, size: Int) throws {
        var toHost = guest.start(), toGuest: [UInt8] = []
        while !toHost.isEmpty || !toGuest.isEmpty {
            toGuest += try pass(toHost, to: &host, size: size).bytes
            toHost = try pass(toGuest, to: &guest, size: size).bytes
            toGuest = []
        }
    }

    private func pass(_ data: [UInt8], to channel: inout SecureChannel, size: Int) throws -> SecureChannel.Output {
        var output = SecureChannel.Output()
        for start in stride(from: 0, to: data.count, by: size) {
            try channel.receive(Array(data[start..<min(start + size, data.count)]), &output)
        }
        return output
    }

    @Test(arguments: [1, 7, 1 << 20]) func theTwoSidesMeetInPiecesOfAnySize(size: Int) throws {
        var guest = SecureChannel(.guest, key: key), host = SecureChannel(.host, key: key)
        try meet(&guest, &host, size: size)
        #expect(guest.isOpen && host.isOpen)
        let long = (0..<40_000).map { UInt8(truncatingIfNeeded: $0) }
        #expect(try pass(guest.seal(long) + guest.seal([5]), to: &host, size: size).received == long + [5])
        #expect(try pass(host.seal(long), to: &guest, size: size).received == long)
        #expect(try pass(host.goodbye(), to: &guest, size: size).isClosed)
    }

    @Test func anotherKeyIsRefused() {
        var guest = SecureChannel(.guest, key: Data(repeating: 4, count: 32)), host = SecureChannel(.host, key: key)
        #expect(throws: SecureChannel.Failure.wrongCode) { try meet(&guest, &host, size: 100) }
        #expect(!guest.isOpen && !host.isOpen)
    }

    @Test func aChangedOrRepeatedMessageIsRefused() throws {
        var guest = SecureChannel(.guest, key: key), host = SecureChannel(.host, key: key)
        try meet(&guest, &host, size: 1000)
        let first = guest.seal([1, 2, 3])
        var changed = first
        changed[changed.count - 20] ^= 1
        var other = host
        #expect(throws: SecureChannel.Failure.broken) { _ = try pass(changed, to: &other, size: 1000) }
        #expect(try pass(first, to: &host, size: 1000).received == [1, 2, 3])
        #expect(throws: SecureChannel.Failure.broken) { _ = try pass(first, to: &host, size: 1000) }
    }

    @Test func nothingIsAcceptedBeforeTheKeys() {
        var host = SecureChannel(.host, key: key)
        #expect(throws: SecureChannel.Failure.broken) { _ = try pass([23, 3, 3, 0, 1, 9], to: &host, size: 10) }
    }

    /// O anúncio do Windows perde os `=` do fim: a sala precisa ser achada mesmo assim, dos dois lados.
    @Test @MainActor func theSaltSurvivesTheAnnouncement() {
        #expect(!RoomCode.randomSalt().base64EncodedString().contains("="))
        for size in 1...18 {
            let salt = Data(0..<UInt8(size)), text = salt.base64EncodedString()
            #expect(RoomFinder.saltData(text) == salt)
            #expect(RoomFinder.saltData(String(text.prefix { $0 != "=" })) == salt)
        }
    }
}
