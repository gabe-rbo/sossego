/// Uma posição de jogo de dois lados, sem sorte nem informação escondida, vista por quem tem a vez.
///
/// Para a busca ser rápida o tipo deve ser uma `struct` pequena, sem vetores.
public protocol SearchPosition: Sendable {
    associatedtype Move: Sendable

    /// Identifica a posição e de quem é a vez. Contadores de empate ficam de fora.
    var key: UInt64 { get }
    /// Meios-lances desde a última jogada sem volta, como uma captura. Zero se nada se repete neste jogo.
    var reversiblePlies: Int { get }
    /// Empate por contagem de lances. A repetição fica por conta da busca.
    var isDrawnByCount: Bool { get }

    /// Acrescenta as jogadas legais, sempre na mesma ordem para a mesma `key`.
    ///
    /// - Parameter noisyOnly: só as que mudam muito a avaliação, como capturas. A busca as segue até a
    ///   posição se acalmar.
    func generateMoves(into moves: inout [Move], noisyOnly: Bool)
    /// Se há jogadas ruidosas e as regras obrigam a escolher uma delas.
    var mustPlayNoisy: Bool { get }
    func applying(_ move: Move) -> Self

    /// Nota para quem tem a vez, com módulo menor que `SearchScore.decisive`.
    var evaluation: Int { get }
    /// Resultado para quem tem a vez quando `generateMoves` não devolve nada: `±SearchScore.win`, zero ou um
    /// valor entre `decisive` e `win` se vencer por mais vale mais.
    var scoreWithoutMoves: Int { get }

    func isQuiet(_ move: Move) -> Bool
    /// De zero a `historySize - 1`. Jogadas parecidas, como mesma origem e destino, dividem o índice.
    func historyIndex(_ move: Move) -> Int
    static var historySize: Int { get }
}

public enum SearchScore {
    /// Vitória. A busca desconta os meios-lances até ela, para preferir a mais curta.
    public static let win = 30_000
    /// Notas além disto são resultados certos, não estimativas.
    public static let decisive = 15_000
    @usableFromInline static let infinity = 32_000
}

public struct SearchLimits: Sendable {
    /// Meios-lances antes de seguir só capturas.
    public var depth: Int
    /// Reproduzível. A primeira iteração sempre termina.
    public var nodes: Int
    /// Trava de segurança para um Mac ocupado. `nil` nos testes.
    public var time: Duration?
    /// Logaritmo do número de posições lembradas, de 16 bytes cada.
    public var tableBits: Int

    public init(depth: Int, nodes: Int = .max, time: Duration? = nil, tableBits: Int = 16) {
        self.depth = depth
        self.nodes = nodes
        self.time = time
        self.tableBits = tableBits
    }
}
