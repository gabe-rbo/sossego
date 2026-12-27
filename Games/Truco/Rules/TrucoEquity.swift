import SuiteCore

/// Chance de ganhar a partida a partir de um placar, supondo lados iguais.
///
/// É o que faz o computador entender que perder quatro pontos com o outro lado em oito é perder o jogo.
struct TrucoEquity: Sendable {
    private let table: [Double]
    private static let side = TrucoOptions.target

    subscript(_ mine: Int, _ theirs: Int) -> Double {
        if mine >= Self.side { return 1 }
        if theirs >= Self.side { return 0 }
        return table[mine * Self.side + theirs]
    }

    static func of(_ ladder: TrucoOptions.Ladder) -> TrucoEquity { all[ladder]! }

    private static let all = Dictionary(uniqueKeysWithValues: TrucoOptions.Ladder.allCases.map {
        ($0, TrucoEquity(values: $0.values))
    })

    private init(values: [Int]) {
        let side = Self.side
        var table = [Double](repeating: 0.5, count: side * side)
        func chance(_ a: Int, _ b: Int) -> Double { a >= side ? 1 : b >= side ? 0 : table[a * side + b] }
        /// Com que frequência a mão termina em cada degrau.
        let steps = [0.62, 0.26, 0.08, 0.04]
        let special = side - values[0]
        // Uma mão só aumenta o placar, então basta ir da soma maior para a menor.
        for sum in stride(from: 2 * side - 2, through: 0, by: -1) {
            for a in max(0, sum - side + 1)...min(side - 1, sum) {
                let b = sum - a
                /// Quem está a uma mão da vitória corre das mãos ruins e joga as outras valendo truco.
                func ahead(_ a: Int, _ b: Int) -> Double {
                    0.3 * chance(a, b + values[0]) + 0.7 * (0.56 + 0.44 * chance(a, b + values[1]))
                }
                let value: Double = switch (a >= special, b >= special) {
                case (true, true): 0.5
                case (true, false): ahead(a, b)
                case (false, true):
                    0.3 * chance(a + values[0], b) + 0.7 * 0.44 * chance(a + values[1], b)
                case (false, false):
                    zip(steps, values).reduce(0) { $0 + $1.0 * (chance(a + $1.1, b) + chance(a, b + $1.1)) / 2 }
                }
                table[a * side + b] = value
            }
        }
        self.table = table
    }
}
