import SuiteCore

public struct NascenteOptions: Codable, Hashable, Sendable {
    public enum Aim: String, CaseIterable, Codable, Sendable {
        /// Mais prestígio quando acabam as rodadas.
        case prestige
        /// Derrubar todos os outros. Se as rodadas acabarem antes, mais vilas.
        case conquest

        public var usualRounds: Int { self == .prestige ? 25 : 40 }
    }

    public enum Size: String, CaseIterable, Codable, Sendable {
        case small, medium, large

        public var grid: HexGrid {
            switch self {
            case .small: .small
            case .medium: .medium
            case .large: .large
            }
        }
    }

    public static let playerRange = 2...4
    public static let roundChoices = [15, 20, 25, 30, 40, 60]

    public var players = 3
    public var level = ComputerLevel.casual
    public var aim = Aim.prestige
    public var size = Size.medium
    /// Rodadas até a contagem. Vale nos dois modos, para nenhuma partida ficar sem fim.
    public var rounds = 25

    public init() {}

    public var grid: HexGrid { size.grid }

    /// Um arquivo mexido não pode criar uma mesa impossível.
    var isValid: Bool { Self.playerRange.contains(players) && Self.roundChoices.contains(rounds) }
}
