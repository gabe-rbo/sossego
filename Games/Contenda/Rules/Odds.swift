/// Chances exatas de um ataque levado até o fim, para cada número de dados na defesa.
struct Odds: Sendable {
    static let limit = 48
    static let table: [Odds] = [Odds(defenseDice: 2), Odds(defenseDice: 3)]

    static func with(defenseDice: Int) -> Odds { table[defenseDice - 2] }

    /// Índices por tropas de quem ataca (contando a que fica) e de quem defende.
    private var win: [Float]
    private var attackersLeft: [Float]
    private var defendersLeft: [Float]

    private init(defenseDice: Int) {
        let side = Self.limit + 1
        win = Array(repeating: 0, count: side * side)
        attackersLeft = win
        defendersLeft = win
        var losses = [[[Double]]](repeating: Array(repeating: [], count: 4), count: 4)
        for a in 1...3 { for d in 1...defenseDice { losses[a][d] = Self.rolls(a, d) } }
        // Somas de tropas restantes já multiplicadas pela chance, divididas no fim.
        var wins = [Double](repeating: 0, count: side * side), kept = wins, stood = wins
        for a in 1..<side {
            for d in 0..<side {
                let index = a * side + d
                if d == 0 { (wins[index], kept[index]) = (1, Double(a)); continue }
                if a == 1 { stood[index] = Double(d); continue }
                let dice = min(3, a - 1), defense = min(defenseDice, d), pairs = min(dice, defense)
                for lost in 0...pairs {
                    let chance = losses[dice][defense][lost], next = (a - lost) * side + d - (pairs - lost)
                    wins[index] += chance * wins[next]
                    kept[index] += chance * kept[next]
                    stood[index] += chance * stood[next]
                }
            }
        }
        for index in wins.indices {
            win[index] = Float(wins[index])
            attackersLeft[index] = wins[index] > 0 ? Float(kept[index] / wins[index]) : 1
            defendersLeft[index] = wins[index] < 1 ? Float(stood[index] / (1 - wins[index])) : 1
        }
    }

    /// Chance de quem ataca perder 0, 1, 2 ou 3 tropas em uma rolagem.
    static func rolls(_ attack: Int, _ defense: Int) -> [Double] {
        var counts = [0, 0, 0, 0]
        let total = (0..<(attack + defense)).reduce(1) { value, _ in value * 6 }
        for roll in 0..<total {
            var rest = roll, dice: [Int] = []
            for _ in 0..<(attack + defense) {
                dice.append(rest % 6)
                rest /= 6
            }
            counts[zip(dice[..<attack].sorted(by: >), dice[attack...].sorted(by: >)).count { $0 <= $1 }] += 1
        }
        return counts.map { Double($0) / Double(total) }
    }

    /// Exércitos maiores que a tabela entram em proporção.
    private func index(_ attack: Int, _ defense: Int) -> (index: Int, scale: Float) {
        let most = max(attack, defense)
        guard most > Self.limit else { return (attack * (Self.limit + 1) + defense, 1) }
        let scale = Float(most) / Float(Self.limit)
        return (max(1, Int(Float(attack) / scale)) * (Self.limit + 1) + max(1, Int((Float(defense) / scale).rounded(.up))), scale)
    }

    func chance(_ attack: Int, _ defense: Int) -> Float { attack < 2 ? 0 : win[index(attack, defense).index] }

    /// Tropas de quem ataca se conquistar, antes de avançar.
    func survivors(_ attack: Int, _ defense: Int) -> Int {
        let place = index(attack, defense)
        return max(2, Int((attackersLeft[place.index] * place.scale).rounded()))
    }

    /// Tropas de quem defende se resistir até quem ataca ficar com uma.
    func defenders(_ attack: Int, _ defense: Int) -> Int {
        let place = index(attack, defense)
        return min(defense, max(1, Int((defendersLeft[place.index] * place.scale).rounded())))
    }
}
