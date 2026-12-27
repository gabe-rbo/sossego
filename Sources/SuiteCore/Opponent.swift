/// Níveis de dificuldade do computador, iguais em todos os jogos com adversário.
///
/// Cada jogo decide o que o nível muda: profundidade de busca, tempo, simulações ou atenção às cartas
/// que já saíram. Um nível nunca pode espiar informação escondida para parecer mais forte.
public enum ComputerLevel: String, CaseIterable, Codable, Comparable, Hashable, Sendable {
    case iniciante, casual, intermediario, forte, mestre

    public var name: String {
        switch self {
        case .iniciante: "Iniciante"
        case .casual: "Casual"
        case .intermediario: "Intermediário"
        case .forte: "Forte"
        case .mestre: "Mestre"
        }
    }

    public static func < (a: Self, b: Self) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

/// Contra quem se joga em um tabuleiro de dois lugares.
public enum Opponent: Codable, Hashable, Sendable {
    /// Outra pessoa no mesmo Mac.
    case person
    case computer(ComputerLevel)

    public var level: ComputerLevel? {
        if case .computer(let level) = self { level } else { nil }
    }
}
