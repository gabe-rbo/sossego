/// O contrato de regras de um jogo. É puro: sem interface, relógio, disco ou aleatoriedade externa.
///
/// `State` guarda a posição completa, inclusive o que o jogador não vê e qualquer
/// `SeededGenerator` necessário durante a partida. Desfazer, salvar e continuar saem de graça daqui.
public protocol GameRules: Sendable {
    /// Dificuldade, tamanho e variantes escolhidas antes de começar.
    associatedtype Options: Codable & Hashable & Sendable
    associatedtype State: Codable & Equatable & Sendable
    /// Uma ação completa do jogador: um gesto que ele espera desfazer de uma vez só.
    associatedtype Move: Codable & Equatable & Sendable

    /// Aumente sempre que mudar a codificação ou o significado de `State`, `Move` ou `Options`.
    /// Partidas salvas com outra versão são descartadas, nunca convertidas.
    static var rulesVersion: Int { get }

    static var defaultOptions: Options { get }

    /// Cria a posição inicial. É determinística: depende só de `options` e `seed`.
    ///
    /// Roda fora da thread principal e pode demorar. Laços longos devem chamar
    /// `try Task.checkCancellation()` com frequência.
    static func newGame(options: Options, seed: UInt64) throws -> State

    /// A posição depois da jogada, ou `nil` se ela for ilegal. É a única autoridade sobre legalidade.
    static func applying(_ move: Move, to state: State) -> State?

    /// Deve sair das regras do jogo, nunca da comparação com uma solução guardada.
    static func status(of state: State) -> GameStatus

    /// Se esta jogada legal mostrou ao jogador algo que estava escondido: a carta comprada, a mão de outro
    /// lugar, a resposta de um adversário. Desfazer e recomeçar não voltam para antes dela.
    ///
    /// Vale para jogadas de qualquer autor, inclusive do computador. É chamada ao desenhar a tela, então
    /// deve ser barata. O padrão é `false`: em paciências e quebra-cabeças, desfazer é livre.
    static func reveals(_ move: Move, from old: State, to new: State) -> Bool
}

extension GameRules {
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool { false }
}

public enum GameStatus: Codable, Equatable, Sendable {
    case playing
    case finished(GameOutcome)

    public var isFinished: Bool { self != .playing }
}

public enum GameOutcome: Codable, Equatable, Sendable {
    /// Quebra-cabeça ou paciência concluídos.
    case solved
    /// Partida solitária perdida.
    case lost
    /// Vitória de um ou mais lugares. Em duplas, inclua os dois parceiros.
    case won(by: [Seat])
    case draw
}

/// Um lugar à mesa, numerado a partir de zero na ordem em que se joga.
public struct Seat: Hashable, Codable, Sendable {
    public let index: Int
    public init(_ index: Int) { self.index = index }
}

// MARK: Vários jogadores

/// Jogos em que lugares diferentes tomam decisões, com ou sem informação escondida.
public protocol MultiplayerRules: GameRules {
    /// Tudo o que um lugar pode saber. Em jogos de cartas, exclua as mãos alheias, a ordem do
    /// monte e o gerador aleatório. É só isto que os jogadores do computador recebem.
    associatedtype Observation: Sendable

    /// Quem decide agora, ou `nil` se a partida acabou.
    static func seatToMove(in state: State) -> Seat?
    static func observation(of state: State, for seat: Seat) -> Observation
}

/// Um adversário ou parceiro controlado pelo computador.
public protocol ComputerPlayer<Rules>: Sendable {
    associatedtype Rules: MultiplayerRules

    /// Escolhe uma jogada legal. Roda fora da thread principal.
    ///
    /// Buscas longas devem verificar `Task.isCancelled` e podem lançar `CancellationError`.
    /// `random` é determinístico para a posição, o que torna as partidas reproduzíveis nos testes.
    func chooseMove(
        from observation: Rules.Observation, seat: Seat, random: inout SeededGenerator
    ) throws -> Rules.Move
}
