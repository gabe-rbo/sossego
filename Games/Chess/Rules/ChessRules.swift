import SuiteCore

/// Xadrez com as regras da FIDE.
///
/// Os empates por repetição e por cinquenta lances são automáticos: a partida termina na terceira
/// ocorrência da posição e ao completar cem meios-lances sem captura nem avanço de peão. Pela FIDE o
/// jogador precisaria reivindicá-los (só a quinta ocorrência e os 75 lances são automáticos), mas num
/// jogo casual a reivindicação só confundiria. O mate no centésimo meio-lance vale como mate.
public enum ChessRules: MultiplayerRules {
    public typealias State = ChessState
    public typealias Move = ChessMove
    public typealias Observation = ChessObservation

    public typealias Opponent = SuiteCore.Opponent

    public enum ColorChoice: String, CaseIterable, Codable, Hashable, Sendable {
        case white, black, random

        public var name: String {
            switch self {
            case .white: "Brancas"
            case .black: "Pretas"
            case .random: "Sortear"
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var opponent: Opponent
        /// Só importa contra o computador.
        public var humanColor: ColorChoice

        public init(opponent: Opponent = .computer(.casual), humanColor: ColorChoice = .white) {
            self.opponent = opponent
            self.humanColor = humanColor
        }
    }

    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> ChessState {
        var random = SeededGenerator(seed: seed)
        let color: ChessColor = switch (options.opponent, options.humanColor) {
        case (.person, _), (_, .white): .white
        case (_, .black): .black
        case (_, .random): random.chance(1, in: 2) ? .white : .black
        }
        return ChessState(position: .initial, opponent: options.opponent, humanColor: color)
    }

    public static func applying(_ move: ChessMove, to state: ChessState) -> ChessState? {
        state.applying(move)
    }

    public static func status(of state: ChessState) -> GameStatus {
        guard let ending = state.ending else { return .playing }
        return .finished(ending.winner.map { .won(by: [$0.seat]) } ?? .draw)
    }

    public static func seatToMove(in state: ChessState) -> Seat? {
        state.ending == nil ? state.position.sideToMove.seat : nil
    }

    public static func observation(of state: ChessState, for seat: Seat) -> ChessObservation {
        ChessObservation(position: state.position, previousKeys: state.previousKeys)
    }
}

/// O que um jogador precisa para decidir: no xadrez, tudo menos quem é o adversário.
public struct ChessObservation: Hashable, Sendable {
    public let position: ChessPosition
    /// `ChessPosition.key` das posições anteriores que ainda podem se repetir, da mais antiga à mais nova.
    public let previousKeys: [UInt64]

    public init(position: ChessPosition, previousKeys: [UInt64] = []) {
        self.position = position
        self.previousKeys = previousKeys
    }
}

/// A posição mais o que a partida precisa lembrar.
public struct ChessState: Codable, Hashable, Sendable {
    public let position: ChessPosition
    /// Posições anteriores desde a última captura ou avanço de peão, sem a atual.
    let previousKeys: [UInt64]
    /// Peças capturadas, na ordem. Uma peça promovida aparece como a peça que era ao sair.
    public let captured: [ChessPiece]
    public let opponent: ChessRules.Opponent
    /// Cor da pessoa contra o computador, já sorteada. Entre duas pessoas é sempre a das brancas.
    public let humanColor: ChessColor
    /// Por que a partida acabou, ou `nil` se continua.
    public let ending: ChessEnding?

    /// Partida que começa numa posição qualquer, sem histórico.
    public init(position: ChessPosition, opponent: ChessRules.Opponent = .person, humanColor: ChessColor = .white) {
        self.init(position: position, previousKeys: [], captured: [], opponent: opponent, humanColor: humanColor)
    }

    private init(
        position: ChessPosition, previousKeys: [UInt64], captured: [ChessPiece],
        opponent: ChessRules.Opponent, humanColor: ChessColor
    ) {
        self.position = position
        self.previousKeys = previousKeys
        self.captured = captured
        self.opponent = opponent
        self.humanColor = humanColor
        ending = Self.ending(position, previousKeys)
    }

    private static func ending(_ position: ChessPosition, _ previousKeys: [UInt64]) -> ChessEnding? {
        if !position.hasLegalMove {
            return position.isInCheck ? .checkmate(winner: position.sideToMove.opposite) : .stalemate
        }
        if position.hasInsufficientMaterial { return .insufficientMaterial }
        if previousKeys.count(where: { $0 == position.key }) >= 2 { return .repetition }
        return position.halfmoveClock >= 100 ? .fiftyMoves : nil
    }

    /// A mesma partida para outra pessoa: contra `opponent`, com as peças de `color`.
    func seen(by color: ChessColor) -> ChessState {
        ChessState(position: position, previousKeys: previousKeys, captured: captured, opponent: opponent,
                   humanColor: color)
    }

    private enum CodingKeys: CodingKey { case position, previousKeys, captured, opponent, humanColor }

    /// O fim da partida é recalculado, nunca lido do arquivo.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            position: try container.decode(ChessPosition.self, forKey: .position),
            previousKeys: try container.decode([UInt64].self, forKey: .previousKeys),
            captured: try container.decode([ChessPiece].self, forKey: .captured),
            opponent: try container.decode(ChessRules.Opponent.self, forKey: .opponent),
            humanColor: try container.decode(ChessColor.self, forKey: .humanColor))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(position, forKey: .position)
        try container.encode(previousKeys, forKey: .previousKeys)
        try container.encode(captured, forKey: .captured)
        try container.encode(opponent, forKey: .opponent)
        try container.encode(humanColor, forKey: .humanColor)
    }

    // MARK: Consultas

    /// O lugar do computador, ou `nil` numa partida entre duas pessoas.
    public var computerSeat: Seat? {
        if case .computer = opponent { humanColor.opposite.seat } else { nil }
    }

    /// Lances legais agora. Vazio se a partida acabou, inclusive por empate.
    public var legalMoves: [ChessMove] { ending == nil ? position.legalMoves() : [] }

    public func legalMoves(from square: ChessSquare) -> [ChessMove] {
        ending == nil ? position.legalMoves(from: square) : []
    }

    /// Peças que `color` já perdeu, da mais valiosa para a menos.
    public func capturedPieces(of color: ChessColor) -> [ChessPiece] {
        captured.filter { $0.color == color }.sorted { $0.kind.rawValue > $1.kind.rawValue }
    }

    func applying(_ move: ChessMove) -> ChessState? {
        guard ending == nil, let next = position.applying(move) else { return nil }
        let taken = position.captureSquare(of: move).flatMap(position.piece(at:))
        return ChessState(
            position: next,
            previousKeys: next.halfmoveClock == 0 ? [] : previousKeys + [position.key],
            captured: captured + (taken.map { [$0] } ?? []),
            opponent: opponent, humanColor: humanColor)
    }
}
