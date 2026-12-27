/// Potências sem depender da biblioteca do sistema: o mesmo resultado em qualquer computador.
enum PoquerMath {
    /// `base` elevado a `power`, para `base` de 0 a 1 e `power` de 0 em diante.
    static func pow(_ base: Double, _ power: Double) -> Double {
        guard base > 0 else { return power == 0 ? 1 : 0 }
        var whole = power.rounded(.down), rest = power - whole, result = 1.0
        while whole > 0 {
            result *= base
            whole -= 1
        }
        // A parte quebrada, por raízes quadradas sucessivas.
        var root = base
        for _ in 0..<24 where rest > 0 {
            root = root.squareRoot()
            rest *= 2
            if rest >= 1 {
                result *= root
                rest -= 1
            }
        }
        return result
    }
}
