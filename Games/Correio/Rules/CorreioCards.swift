import SuiteCore

/// Quem está na festa. O número decide quem vence no fim da rodada.
public enum Guest: Int, CaseIterable, Codable, Hashable, Sendable {
    case gossip = 1, neighbor, bully, godmother, dancer, courier, bride, crush

    /// Quantas cartas de cada um há no baralho de 16.
    public var copies: Int {
        switch self {
        case .gossip: 5
        case .neighbor, .bully, .godmother, .dancer: 2
        case .courier, .bride, .crush: 1
        }
    }

    /// Age sobre alguém da mesa.
    public var needsTarget: Bool {
        switch self {
        case .gossip, .neighbor, .bully, .dancer, .courier: true
        case .godmother, .bride, .crush: false
        }
    }
}

public struct CorreioOptions: Codable, Hashable, Sendable {
    public enum Length: String, CaseIterable, Codable, Hashable, Sendable { case single, short, long }

    /// De 2 a 4, contando você.
    public var players: Int
    public var level: ComputerLevel
    public var length: Length
    /// No empate do fim da rodada, vence quem descartou a maior soma. Sem isso, todos os empatados vencem.
    public var breaksTies: Bool
    /// Com dois jogadores, três cartas saem do jogo à vista.
    public var opensThree: Bool

    public init(
        players: Int = 4, level: ComputerLevel = .casual, length: Length = .short, breaksTies: Bool = true,
        opensThree: Bool = true
    ) {
        self.players = players
        self.level = level
        self.length = length
        self.breaksTies = breaksTies
        self.opensThree = opensThree
    }

    public static let playerRange = 2...4

    /// Rodadas a vencer para levar a partida.
    public var goal: Int {
        switch length {
        case .single: 1
        case .short: players == 2 ? 3 : 2
        case .long: [7, 5, 4][players - 2]
        }
    }
}

/// O que aconteceu na rodada, à vista de todos.
public enum CorreioEvent: Codable, Equatable, Sendable {
    /// `guess` só existe para a fofoqueira. Sem `target`, ninguém podia ser escolhido.
    case played(Int, Guest, target: Int?, guess: Guest?)
    case guessed(right: Bool)
    /// `loser` é `nil` no empate.
    case compared(loser: Int?)
    case discarded(Int, Guest)
    case out(Int, Guest)
}
