import Foundation

/// O TLS 1.2 com chave combinada (RFC 5246, 4279 e 5487), só na única forma que as salas usam no Mac:
/// `TLS_PSK_WITH_AES_128_GCM_SHA256`, sem retomada nem renegociação. O Windows não oferece chave combinada pronta.
///
/// Não mexe na rede: recebe os bytes que chegaram e devolve os que devem sair.
struct SecureChannel {
    enum Role { case guest, host }
    enum Failure: Error { case wrongCode, broken }

    struct Output {
        /// O que mandar ao outro lado, mesmo que uma falha venha logo depois.
        var bytes: [UInt8] = []
        var received: [UInt8] = []
        /// O outro lado se despediu.
        var isClosed = false
    }

    private enum Step { case hello, keys, cipher, finished, open }
    private enum Kind { static let cipher: UInt8 = 20, alert: UInt8 = 21, handshake: UInt8 = 22, data: UInt8 = 23 }
    private enum Message {
        static let guestHello: UInt8 = 1, hostHello: UInt8 = 2, hostKeys: UInt8 = 12, hostDone: UInt8 = 14
        static let guestKeys: UInt8 = 16, finished: UInt8 = 20
    }

    private static let suite: [UInt8] = [0x00, 0xA8]
    private static let identity = Array("sossego".utf8)
    /// O maior texto de um registro, pela norma.
    private static let recordLimit = 1 << 14

    private struct Direction {
        var key: [UInt8] = []
        var salt: [UInt8] = []
        var count: UInt64 = 0
        var isOn = false
    }

    private let role: Role
    private let psk: [UInt8]
    private var step = Step.hello
    private var guestRandom: [UInt8] = []
    private var hostRandom: [UInt8] = []
    private var master: [UInt8] = []
    private var sending = Direction()
    private var receiving = Direction()
    private var transcript: [UInt8] = []
    private var raw: [UInt8] = []
    private var handshake: [UInt8] = []

    var isOpen: Bool { step == .open }

    init(_ role: Role, key: Data) {
        (self.role, psk) = (role, Array(key))
    }

    /// O primeiro passo é de quem entra; quem recebe espera.
    mutating func start() -> [UInt8] {
        guard role == .guest else { return [] }
        guestRandom = Secrets.random(32)
        // Versão, sorteio, sem sessão anterior, uma cifra, sem compressão e o aviso de que não haverá renegociação.
        let hello: [UInt8] = [3, 3] + guestRandom + [0] + [0, 2] + Self.suite + [1, 0] + [0, 5, 0xFF, 0x01, 0, 1, 0]
        return say(Message.guestHello, hello)
    }

    mutating func seal(_ data: [UInt8]) -> [UInt8] {
        var result: [UInt8] = []
        result.reserveCapacity(data.count + 64)
        for start in stride(from: 0, to: data.count, by: Self.recordLimit) {
            result += record(Kind.data, Array(data[start..<min(start + Self.recordLimit, data.count)]))
        }
        return result
    }

    /// A despedida combinada, para o outro lado saber que nada se perdeu.
    mutating func goodbye() -> [UInt8] { record(Kind.alert, [1, 0]) }

    // MARK: Entrada

    /// - Parameter output: recebe o que já pode sair ou ser entregue, mesmo quando a função falha.
    mutating func receive(_ bytes: [UInt8], _ output: inout Output) throws(Failure) {
        raw += bytes
        var start = 0
        defer { raw.removeFirst(start) }
        while raw.count - start >= 5, !output.isClosed {
            let count = Int(raw[start + 3]) << 8 | Int(raw[start + 4])
            guard raw[start + 1] == 3, count <= Self.recordLimit + 256 else { throw .broken }
            guard raw.count - start >= 5 + count else { return }
            let kind = raw[start]
            let body = Array(raw[(start + 5)..<(start + 5 + count)])
            start += 5 + count
            try take(kind, body, &output)
        }
    }

    private mutating func take(_ kind: UInt8, _ body: [UInt8], _ output: inout Output) throws(Failure) {
        var body = body
        if receiving.isOn {
            guard body.count >= 24 else { throw .broken }
            let nonce = Array(body.prefix(8)), sealed = Array(body.dropFirst(8))
            let extra = Self.bytes(receiving.count) + [kind, 3, 3] + Self.short(sealed.count - 16)
            guard let text = Secrets.open(sealed, key: receiving.key, nonce: receiving.salt + nonce, extra: extra) else {
                output.bytes += record(Kind.alert, [2, 20])
                throw isOpen ? .broken : .wrongCode
            }
            receiving.count += 1
            body = text
        }
        switch kind {
        case Kind.handshake:
            // Depois de aberta, uma nova negociação não é aceita.
            guard !isOpen else { throw .broken }
            handshake += body
            while handshake.count >= 4 {
                let count = Int(handshake[1]) << 16 | Int(handshake[2]) << 8 | Int(handshake[3])
                guard count <= Self.recordLimit else { throw .broken }
                guard handshake.count >= 4 + count else { return }
                let whole = Array(handshake.prefix(4 + count))
                handshake.removeFirst(4 + count)
                try hear(whole, &output)
            }
        case Kind.cipher:
            guard step == .cipher, body == [1], handshake.isEmpty else { throw .broken }
            receiving.isOn = true
            step = .finished
        case Kind.data:
            guard isOpen else { throw .broken }
            output.received += body
        case Kind.alert:
            guard body.count == 2 else { throw .broken }
            if body[1] == 0 { return output.isClosed = true }
            // Antes de abrir, só uma chave diferente explica a recusa do outro lado depois das chaves.
            throw step == .cipher || step == .finished || step == .keys ? .wrongCode : .broken
        default:
            throw .broken
        }
    }

    private mutating func hear(_ whole: [UInt8], _ output: inout Output) throws(Failure) {
        let body = Array(whole.dropFirst(4))
        switch (role, step, whole[0]) {
        case (.guest, .hello, Message.hostHello):
            transcript += whole
            guard body.count >= 38, body[0] == 3, body[1] == 3 else { throw .broken }
            hostRandom = Array(body[2..<34])
            let session = Int(body[34])
            guard body.count >= 38 + session, Array(body[(35 + session)..<(37 + session)]) == Self.suite, body[37 + session] == 0
            else { throw .broken }
            step = .keys
        case (.guest, .keys, Message.hostKeys):
            // Só uma dica de qual chave usar; aqui só existe uma.
            transcript += whole
        case (.guest, .keys, Message.hostDone):
            transcript += whole
            guard body.isEmpty else { throw .broken }
            output.bytes += say(Message.guestKeys, Self.short(Self.identity.count) + Self.identity)
            deriveKeys()
            output.bytes += finish()
            step = .cipher
        case (.host, .hello, Message.guestHello):
            transcript += whole
            try hearHello(body)
            hostRandom = Secrets.random(32)
            output.bytes += say(Message.hostHello, [3, 3] + hostRandom + [0] + Self.suite + [0] + [0, 5, 0xFF, 0x01, 0, 1, 0])
            output.bytes += say(Message.hostDone, [])
            step = .keys
        case (.host, .keys, Message.guestKeys):
            transcript += whole
            guard body == Self.short(Self.identity.count) + Self.identity else { throw .broken }
            deriveKeys()
            step = .cipher
        case (_, .finished, Message.finished):
            let expected = proof(of: role == .guest ? .host : .guest)
            // Compara tudo, sem parar na primeira diferença.
            guard body.count == expected.count, zip(body, expected).reduce(0, { $0 | ($1.0 ^ $1.1) }) == 0 else { throw .wrongCode }
            transcript += whole
            if role == .host { output.bytes += finish() }
            step = .open
        default:
            throw .broken
        }
    }

    private mutating func hearHello(_ body: [UInt8]) throws(Failure) {
        guard body.count >= 35, body[0] == 3, body[1] >= 3 else { throw .broken }
        guestRandom = Array(body[2..<34])
        var place = 35 + Int(body[34])
        guard body.count >= place + 2 else { throw .broken }
        let count = Int(body[place]) << 8 | Int(body[place + 1])
        place += 2
        guard count % 2 == 0, body.count >= place + count,
            stride(from: place, to: place + count, by: 2).contains(where: { Array(body[$0..<($0 + 2)]) == Self.suite })
        else { throw .broken }
    }

    // MARK: Saída

    private mutating func say(_ kind: UInt8, _ body: [UInt8]) -> [UInt8] {
        let whole = [kind, UInt8(body.count >> 16)] + Self.short(body.count & 0xFFFF) + body
        transcript += whole
        return record(Kind.handshake, whole)
    }

    private mutating func finish() -> [UInt8] {
        let change = record(Kind.cipher, [1])
        sending.isOn = true
        return change + say(Message.finished, proof(of: role))
    }

    private mutating func record(_ kind: UInt8, _ text: [UInt8]) -> [UInt8] {
        guard sending.isOn else { return [kind, 3, 3] + Self.short(text.count) + text }
        // O contador nunca se repete com a mesma chave, que é o que a cifra exige.
        let nonce = Self.bytes(sending.count)
        let sealed = Secrets.seal(
            text, key: sending.key, nonce: sending.salt + nonce, extra: nonce + [kind, 3, 3] + Self.short(text.count))
        sending.count += 1
        return [kind, 3, 3] + Self.short(nonce.count + sealed.count) + nonce + sealed
    }

    // MARK: Chaves

    private mutating func deriveKeys() {
        let blank = Self.short(psk.count) + [UInt8](repeating: 0, count: psk.count)
        master = Self.expand(blank + Self.short(psk.count) + psk, "master secret", guestRandom + hostRandom, count: 48)
        let block = Self.expand(master, "key expansion", hostRandom + guestRandom, count: 40)
        let guest = Direction(key: Array(block[0..<16]), salt: Array(block[32..<36]))
        let host = Direction(key: Array(block[16..<32]), salt: Array(block[36..<40]))
        (sending, receiving) = role == .guest ? (guest, host) : (host, guest)
    }

    private func proof(of role: Role) -> [UInt8] {
        Self.expand(master, role == .guest ? "client finished" : "server finished", Secrets.sha256(transcript), count: 12)
    }

    /// A função que o TLS 1.2 usa para tirar bytes de um segredo.
    static func expand(_ secret: [UInt8], _ label: String, _ seed: [UInt8], count: Int) -> [UInt8] {
        let seed = Array(label.utf8) + seed
        var result: [UInt8] = [], link = seed
        while result.count < count {
            link = Secrets.hmac(key: secret, link)
            result += Secrets.hmac(key: secret, link + seed)
        }
        return Array(result.prefix(count))
    }

    private static func short(_ value: Int) -> [UInt8] { [UInt8(value >> 8), UInt8(value & 0xFF)] }
    private static func bytes(_ value: UInt64) -> [UInt8] { withUnsafeBytes(of: value.bigEndian, Array.init) }
}
