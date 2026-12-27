import Foundation

/// O contrato de um jogo em tempo real, como defesa de torres ou arcade.
///
/// A simulação anda em passos fixos, separada do desenho: o mesmo começo com as mesmas ações nos mesmos
/// passos dá sempre o mesmo resultado, em qualquer tela. Não há desfazer; o arquivo salvo é a posição.
public protocol RealtimeRules: Sendable {
    associatedtype Options: Codable & Hashable & Sendable
    /// A posição completa, inclusive o `SeededGenerator` do que ainda vai ser sorteado.
    associatedtype State: Codable & Equatable & Sendable
    /// Uma ação do jogador, como construir uma torre ou mudar de direção.
    associatedtype Input: Codable & Equatable & Sendable

    /// Aumente quando mudar o formato ou o sentido de `State` ou `Options`.
    static var rulesVersion: Int { get }
    static var defaultOptions: Options { get }
    /// Passos da simulação por segundo. 60 basta para quase tudo.
    static var ticksPerSecond: Int { get }
    /// Se dá para agir com o jogo pausado, como planejar torres com calma.
    static var acceptsInputWhilePaused: Bool { get }

    static func newGame(options: Options, seed: UInt64) throws -> State
    /// Aplica a ação entre dois passos. Devolve `false`, sem mudar nada, se ela não vale agora.
    static func apply(_ input: Input, to state: inout State) -> Bool
    /// Avança um passo. Não consulte o relógio: o tempo do jogo é a contagem de passos.
    static func tick(_ state: inout State)
    static func status(of state: State) -> GameStatus
}

extension RealtimeRules {
    public static var ticksPerSecond: Int { 60 }
    public static var acceptsInputWhilePaused: Bool { false }
}

/// Uma partida em tempo real, sem interface nem relógio.
public struct RealtimeRun<R: RealtimeRules>: Sendable {
    public let options: R.Options
    public let seed: UInt64
    public private(set) var state: R.State
    /// Tempo que já passou mas ainda não completou um passo.
    private var pending: Duration = .zero
    /// Quanto já se jogou, para perguntar antes de apagar uma partida longa.
    public private(set) var played: Duration = .zero

    public static var step: Duration { .seconds(1) / R.ticksPerSecond }

    public init(options: R.Options, seed: UInt64) throws {
        self.options = options
        self.seed = seed
        state = try R.newGame(options: options, seed: seed)
    }

    public var status: GameStatus { R.status(of: state) }
    /// Fração do próximo passo que já passou, de 0 a 1, para desenhar movimentos suaves.
    public var progress: Double { pending / Self.step }

    /// Avança a simulação pelo tempo dado, em passos inteiros.
    public mutating func advance(by time: Duration) {
        guard !status.isFinished else { return }
        pending += time
        while pending >= Self.step {
            pending -= Self.step
            played += Self.step
            R.tick(&state)
            if status.isFinished {
                pending = .zero
                return
            }
        }
    }

    @discardableResult
    public mutating func apply(_ input: R.Input) -> Bool {
        guard !status.isFinished, R.apply(input, to: &state) else { return false }
        // Em um jogo que se monta em pausa, o relógio parado não mostra o trabalho feito.
        if R.acceptsInputWhilePaused { played += .seconds(4) }
        return true
    }
}

// MARK: Salvar

extension RealtimeRun {
    private struct Record: Codable {
        var options: R.Options
        var seed: UInt64
        var state: R.State
        /// Falta nas partidas salvas antes de isto existir.
        var played: Duration?
    }

    public func encoded(game: String) throws -> Data {
        try SaveEnvelope.encode(
            Record(options: options, seed: seed, state: state, played: played), game: game, rulesVersion: R.rulesVersion)
    }

    public init(decoding data: Data, game: String) throws {
        let record = try SaveEnvelope.decode(Record.self, from: data, game: game, rulesVersion: R.rulesVersion)
        options = record.options
        seed = record.seed
        state = record.state
        // Sem saber, é melhor perguntar à toa do que apagar horas de jogo.
        played = record.played ?? .seconds(3600)
    }
}
