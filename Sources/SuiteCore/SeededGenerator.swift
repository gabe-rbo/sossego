/// Gerador determinístico xoshiro256** (Blackman e Vigna, domínio público), semeado por SplitMix64.
///
/// Use sempre este gerador nas regras: a mesma semente produz a mesma partida em qualquer versão do
/// sistema. `Array.shuffled(using:)` e `Int.random(in:using:)` da biblioteca padrão não garantem isso
/// entre versões, por isso existem `shuffle` e `int(below:)` aqui.
public struct SeededGenerator: RandomNumberGenerator, Codable, Equatable, Sendable {
    private var s0: UInt64
    private var s1: UInt64
    private var s2: UInt64
    private var s3: UInt64

    public init(seed: UInt64) {
        var x = seed
        func splitMix() -> UInt64 {
            x &+= 0x9E37_79B9_7F4A_7C15
            var z = x
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        s0 = splitMix()
        s1 = splitMix()
        s2 = splitMix()
        s3 = splitMix()
    }

    public mutating func next() -> UInt64 {
        func rotl(_ v: UInt64, _ k: UInt64) -> UInt64 { (v << k) | (v >> (64 - k)) }
        let result = rotl(s1 &* 5, 7) &* 9
        let t = s1 << 17
        s2 ^= s0
        s3 ^= s1
        s1 ^= s2
        s0 ^= s3
        s2 ^= t
        s3 = rotl(s3, 45)
        return result
    }

    /// Inteiro uniforme em `0..<bound`, sem viés (rejeição de Lemire).
    public mutating func int(below bound: Int) -> Int {
        precondition(bound > 0, "O limite precisa ser positivo.")
        let n = UInt64(bound)
        var product = next().multipliedFullWidth(by: n)
        if product.low < n {
            let threshold = (0 &- n) % n
            while product.low < threshold { product = next().multipliedFullWidth(by: n) }
        }
        return Int(product.high)
    }

    /// Verdadeiro com probabilidade `numerator / denominator`.
    public mutating func chance(_ numerator: Int, in denominator: Int) -> Bool {
        int(below: denominator) < numerator
    }

    /// Embaralhamento de Fisher–Yates: todas as permutações são igualmente prováveis.
    public mutating func shuffle<T>(_ items: inout [T]) {
        guard items.count > 1 else { return }
        for i in stride(from: items.count - 1, to: 0, by: -1) {
            items.swapAt(i, int(below: i + 1))
        }
    }

    public mutating func shuffled<T>(_ items: some Sequence<T>) -> [T] {
        var copy = Array(items)
        shuffle(&copy)
        return copy
    }

    public mutating func element<T>(of items: [T]) -> T? {
        items.isEmpty ? nil : items[int(below: items.count)]
    }
}
