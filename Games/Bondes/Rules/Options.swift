import SuiteCore

/// Quanto a cidade aperta.
public enum Pace: Int, Codable, CaseIterable, Sendable {
    case calm, normal, busy, frantic

    public var name: String {
        switch self {
        case .calm: "Tranquilo"
        case .normal: "Normal"
        case .busy: "Agitado"
        case .frantic: "Caótico"
        }
    }

    /// Segundos entre dois passageiros em um ponto, no começo da partida.
    var arrivalInterval: Double { [12, 10, 8.5, 7.2][rawValue] }
    /// Em quantos segundos o movimento dobra.
    var doublingTime: Double { [420, 330, 270, 220][rawValue] }
    /// Segundos entre dois pontos novos, no começo.
    var openingInterval: Double { [25, 21, 18, 15.5][rawValue] }
    /// Segundos que um ponto aguenta lotado.
    public var tolerance: Double { [60, 45, 36, 28][rawValue] }
    var startingCoins: Int { [20, 10, 5, 0][rawValue] }

    /// Passageiros entregues para o bronze, a prata e o ouro.
    public var medals: [Int] { [[500, 1200, 2400], [300, 800, 1600], [250, 650, 1300], [150, 450, 900]][rawValue] }
}

public struct BondesOptions: Codable, Hashable, Sendable {
    /// Índice em `Town.all`.
    public var town: Int
    public var pace: Pace
    /// Sem derrota: a cidade cresce para sempre. Não conta para recordes.
    public var isEndless: Bool

    public init(town: Int = 0, pace: Pace = .normal, isEndless: Bool = false) {
        self.town = town
        self.pace = pace
        self.isEndless = isEndless
    }

    /// Cada cidade e cada ritmo têm o seu recorde.
    public var recordMode: String? { isEndless ? nil : "\(town)-\(pace.rawValue)" }
}
