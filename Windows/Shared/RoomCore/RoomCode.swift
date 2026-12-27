import Foundation

/// O código que se dita para entrar em uma sala, como `K7M-2QX`.
///
/// Ele nunca trafega nem é anunciado. Dele sai a chave que protege a conexão, então só quem o tem consegue entrar.
/// Vale enquanto a sala existe.
public struct RoomCode: Hashable, Sendable, CustomStringConvertible {
    /// Sem 0, O, 1, I e L, que se confundem ao ler em voz alta.
    static let alphabet = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
    public static let length = 6

    let characters: String

    /// Sorteia com o gerador do sistema: aqui a imprevisibilidade importa, ao contrário dos jogos.
    public static func random() -> RoomCode {
        RoomCode(characters: String((0..<length).map { _ in alphabet.randomElement()! }))
    }

    private init(characters: String) { self.characters = characters }

    /// Aceita minúsculas, espaços e hífen. Devolve `nil` se ainda não é um código inteiro.
    public init?(_ text: String) {
        let typed = Self.typed(text)
        guard typed.count == Self.length else { return nil }
        characters = typed
    }

    /// Só os caracteres que podem estar em um código, em maiúsculas.
    static func typed(_ text: String) -> String {
        String(text.uppercased().filter(alphabet.contains).prefix(length))
    }

    /// Arruma o que foi digitado até aqui, com o hífen no meio.
    public static func formatted(_ text: String) -> String {
        let typed = typed(text)
        return typed.count > length / 2 ? "\(typed.prefix(length / 2))-\(typed.dropFirst(length / 2))" : typed
    }

    public var description: String { Self.formatted(characters) }

    /// A chave da conexão. É lenta de propósito, para que adivinhar códigos a partir do tráfego gravado custe caro;
    /// `salt` é sorteado por sala, para que nada possa ser calculado de antemão. Rode fora da thread principal.
    func key(salt: Data, rounds: UInt32 = 1_000_000) -> Data {
        Data(Secrets.stretch(Array(characters.utf8), salt: Array(salt), rounds: rounds))
    }

    /// O anúncio do Windows perde os `=` do fim do texto em Base64. Com um tamanho múltiplo de três, não há nenhum.
    static func randomSalt() -> Data {
        Data(Secrets.random(18))
    }
}
