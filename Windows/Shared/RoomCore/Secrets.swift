import Foundation
#if os(Windows)
import WinNet
#else
import CommonCrypto
import CryptoKit
#endif

/// As contas de criptografia, todas feitas pelo sistema.
enum Secrets {
    static func random(_ count: Int) -> [UInt8] {
        #if os(Windows)
        var bytes = [UInt8](repeating: 0, count: count)
        precondition(wn_random(&bytes, UInt32(count)) == 1)
        return bytes
        #else
        return (0..<count).map { _ in UInt8.random(in: .min ... .max) }
        #endif
    }

    static func sha256(_ data: [UInt8]) -> [UInt8] {
        #if os(Windows)
        var hash = [UInt8](repeating: 0, count: 32)
        precondition(wn_sha256(data, UInt32(data.count), &hash) == 1)
        return hash
        #else
        return Array(SHA256.hash(data: data))
        #endif
    }

    static func hmac(key: [UInt8], _ data: [UInt8]) -> [UInt8] {
        #if os(Windows)
        var code = [UInt8](repeating: 0, count: 32)
        precondition(wn_hmac_sha256(key, UInt32(key.count), data, UInt32(data.count), &code) == 1)
        return code
        #else
        return Array(HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: key)))
        #endif
    }

    static func stretch(_ password: [UInt8], salt: [UInt8], rounds: UInt32) -> [UInt8] {
        var key = [UInt8](repeating: 0, count: 32)
        #if os(Windows)
        precondition(wn_pbkdf2(
            password, UInt32(password.count), salt, UInt32(salt.count), UInt64(rounds), &key, UInt32(key.count)) == 1)
        #else
        precondition(CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2), password.map { CChar(bitPattern: $0) }, password.count, salt, salt.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &key, key.count) == Int32(kCCSuccess))
        #endif
        return key
    }

    /// AES-GCM. Devolve o texto cifrado com a prova de 16 bytes no fim.
    static func seal(_ text: [UInt8], key: [UInt8], nonce: [UInt8], extra: [UInt8]) -> [UInt8] {
        #if os(Windows)
        var sealed = [UInt8](repeating: 0, count: text.count), tag = [UInt8](repeating: 0, count: 16)
        precondition(wn_aes_gcm(
            1, key, UInt32(key.count), nonce, extra, UInt32(extra.count), text, UInt32(text.count), &sealed, &tag) == 1)
        return sealed + tag
        #else
        let box = try! AES.GCM.seal(text, using: SymmetricKey(data: key), nonce: AES.GCM.Nonce(data: nonce), authenticating: extra)
        return Array(box.ciphertext + box.tag)
        #endif
    }

    /// `nil` se a chave é outra ou alguém mexeu no texto.
    static func open(_ sealed: [UInt8], key: [UInt8], nonce: [UInt8], extra: [UInt8]) -> [UInt8]? {
        guard sealed.count >= 16 else { return nil }
        let body = Array(sealed.dropLast(16))
        var tag = Array(sealed.suffix(16))
        #if os(Windows)
        var text = [UInt8](repeating: 0, count: body.count)
        guard wn_aes_gcm(
            0, key, UInt32(key.count), nonce, extra, UInt32(extra.count), body, UInt32(body.count), &text, &tag) == 1
        else { return nil }
        return text
        #else
        tag = Array(tag)
        guard let box = try? AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: body, tag: tag),
            let text = try? AES.GCM.open(box, using: SymmetricKey(data: key), authenticating: extra)
        else { return nil }
        return Array(text)
        #endif
    }
}
