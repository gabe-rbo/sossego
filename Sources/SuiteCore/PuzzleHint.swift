/// O próximo passo de um quebra-cabeça, com o motivo.
public protocol PuzzleHint: Sendable {
    associatedtype Move
    /// Pronta para jogar. Sempre aproxima da solução ou desfaz um engano.
    var move: Move { get }
    /// Por que ela é forçada, em uma ou duas frases para o jogador.
    var explanation: String { get }
}
