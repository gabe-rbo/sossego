import SuiteCore

/// Quanto a região aperta.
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

    /// Segundos entre dois pedidos em um comércio, no começo da partida.
    var orderInterval: Double { [11, 9.5, 8.2, 7][rawValue] }
    /// Em quantos segundos a procura dobra.
    var doublingTime: Double { [230, 170, 135, 105][rawValue] }
    /// Segundos entre duas construções, no começo.
    var openingInterval: Double { [16, 13.5, 11.5, 9.5][rawValue] }
    /// Segundos que um comércio aguenta com pedidos demais.
    public var tolerance: Double { [60, 45, 36, 28][rawValue] }
    var startingTiles: Int { [34, 28, 24, 20][rawValue] }

    /// Entregas para o bronze, a prata e o ouro.
    public var medals: [Int] { [[500, 1500, 4000], [300, 1000, 2500], [200, 700, 2000], [100, 500, 1500]][rawValue] }
}

public struct VaivemOptions: Codable, Hashable, Sendable {
    /// Índice em `Region.all`.
    public var region: Int
    public var pace: Pace
    /// Sem derrota. Não conta para recordes.
    public var isEndless: Bool

    public init(region: Int = 0, pace: Pace = .normal, isEndless: Bool = false) {
        self.region = region
        self.pace = pace
        self.isEndless = isEndless
    }

    public var recordMode: String? { isEndless ? nil : "\(region)-\(pace.rawValue)" }
}
