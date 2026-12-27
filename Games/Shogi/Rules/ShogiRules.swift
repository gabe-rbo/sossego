import SuiteCore

public enum ShogiRules: MultiplayerRules {
    public static let rulesVersion = 1
    public typealias State = ShogiState
    public typealias Move = ShogiMove

    /// O que o jogador mais forte tira do próprio lado antes de começar. As peças tiradas não entram no jogo.
    public enum Handicap: String, CaseIterable, Codable, Hashable, Sendable {
        case none, lance, bishop, rook, rookLance, two, four, six, eight, ten

        public var name: String {
            switch self {
            case .none: "Nenhuma"
            case .lance: "Uma lança"
            case .bishop: "Bispo"
            case .rook: "Torre"
            case .rookLance: "Torre e lança"
            case .two: "Duas peças"
            case .four: "Quatro peças"
            case .six: "Seis peças"
            case .eight: "Oito peças"
            case .ten: "Dez peças"
            }
        }

        /// A última fileira e a de torre e bispo de quem dá a vantagem, vistas por quem a recebe.
        var rows: String {
            let back = switch self {
            case .none, .bishop, .rook, .two: "lnsgkgsnl"
            // A lança da esquerda de quem joga para baixo.
            case .lance, .rookLance: "lnsgkgsn1"
            case .four: "1nsgkgsn1"
            case .six: "2sgkgs2"
            case .eight: "3gkg3"
            case .ten: "4k4"
            }
            let front = switch self {
            case .none, .lance: "1r5b1"
            case .bishop: "1r7"
            case .rook, .rookLance: "7b1"
            default: "9"
            }
            return back + "/" + front
        }
    }

    /// O lado da pessoa contra o computador. Com vantagem, quem a dá é quem joga primeiro.
    public enum SideChoice: String, CaseIterable, Codable, Hashable, Sendable {
        case first, second, random
    }

    public struct Options: Codable, Hashable, Sendable {
        public var opponent = Opponent.computer(.casual)
        public var side = SideChoice.first
        public var handicap = Handicap.none
        /// Vence quem leva o rei ao campo adversário com peças bastantes.
        public var countsEntry = true

        public init() {}
    }

    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var random = SeededGenerator(seed: seed)
        // As de cima começam quando dão vantagem.
        let first: ShogiColor = options.handicap == .none ? .black : .white
        let color: ShogiColor = switch (options.opponent.level, options.side) {
        case (nil, _): .black
        case (_, .first): first
        case (_, .second): first.opposite
        case (_, .random): random.chance(1, in: 2) ? .black : .white
        }
        let sfen = options.handicap.rows + "/ppppppppp/9/9/9/PPPPPPPPP/1B5R1/LNSGKGSNL \(first == .black ? "b" : "w") -"
        return ShogiState(position: ShogiPosition(sfen: sfen)!, options: options, humanColor: color)
    }

    public static func applying(_ move: Move, to state: State) -> State? { state.applying(move) }

    public static func status(of state: State) -> GameStatus {
        switch state.ending {
        case nil: .playing
        case .mate(let winner), .entry(let winner), .perpetual(let winner): .finished(.won(by: [winner.seat]))
        case .repetition, .tooLong: .finished(.draw)
        }
    }

    public static func seatToMove(in state: State) -> Seat? { state.ending == nil ? state.position.side.seat : nil }

    /// Nada é escondido.
    public static func observation(of state: State, for seat: Seat) -> State { state }
}

public struct ShogiState: Codable, Equatable, Sendable {
    public enum Ending: Codable, Hashable, Sendable {
        /// Quem tem a vez não tem lance legal, em xeque ou não.
        case mate(winner: ShogiColor)
        case entry(winner: ShogiColor)
        /// A posição se repetiu só com xeques do outro lado, que perde.
        case perpetual(winner: ShogiColor)
        case repetition
        case tooLong

        public var winner: ShogiColor? {
            switch self {
            case .mate(let winner), .entry(let winner), .perpetual(let winner): winner
            case .repetition, .tooLong: nil
            }
        }
    }

    /// Lances até a partida ser dada por empatada.
    public static let limit = 500

    public private(set) var position: ShogiPosition
    public let options: ShogiRules.Options
    /// Lado da pessoa contra o computador, ou de quem olha em sala.
    public internal(set) var humanColor: ShogiColor
    public private(set) var moveCount = 0
    public private(set) var lastMove: ShogiMove?
    public private(set) var ending: Ending?
    /// Posições anteriores, e se quem jogava estava em xeque.
    private(set) var history: [Past] = []

    struct Past: Codable, Equatable, Sendable {
        let key: UInt64
        let isInCheck: Bool
    }

    public init(position: ShogiPosition, options: ShogiRules.Options, humanColor: ShogiColor = .black) {
        self.position = position
        self.options = options
        self.humanColor = humanColor
        ending = findEnding()
    }

    /// O lugar do computador, ou `nil` entre duas pessoas.
    public var computerSeat: Seat? { options.opponent.level == nil ? nil : humanColor.opposite.seat }

    public var legalMoves: [ShogiMove] { ending == nil ? position.legalMoves : [] }

    /// Quem dá a vantagem, ou `nil`.
    public var giver: ShogiColor? { options.handicap == .none ? nil : .white }

    func applying(_ move: ShogiMove) -> ShogiState? {
        guard legalMoves.contains(move) else { return nil }
        return playing(move)
    }

    /// Como `applying`, para lances que já se sabe legais.
    func playing(_ move: ShogiMove) -> ShogiState {
        var next = self
        next.history.append(Past(key: position.key, isInCheck: position.isInCheck))
        next.position = position.applying(move)
        next.moveCount += 1
        next.lastMove = move
        next.ending = next.findEnding()
        return next
    }

    private func findEnding() -> Ending? {
        let side = position.side
        guard position.hasMoves else { return .mate(winner: side.opposite) }
        let earlier = history.indices.filter { history[$0].key == position.key }
        if earlier.count >= 3 {
            // Desde a primeira das quatro vezes, um dos lados só deu xeques?
            let checks = history[(earlier[0] + 1)...] + [Past(key: position.key, isInCheck: position.isInCheck)]
            let mine = checks.reversed().enumerated().filter { $0.offset % 2 == 0 }, theirs = checks.reversed().enumerated().filter { $0.offset % 2 == 1 }
            if mine.allSatisfy(\.element.isInCheck) { return .perpetual(winner: side) }
            if theirs.allSatisfy(\.element.isInCheck) { return .perpetual(winner: side.opposite) }
            return .repetition
        }
        if options.countsEntry, position.canClaimEntry { return .entry(winner: side) }
        return moveCount >= Self.limit ? .tooLong : nil
    }
}

extension ShogiRules: RoomRules {
    public static func seatCount(_ options: Options) -> Int { 2 }

    public static func roomOptions(_ options: Options) -> Options {
        var options = options
        options.opponent = options.opponent.inRoom
        return options
    }

    public static func hostSeat(in state: State) -> Seat { state.humanColor.seat }

    /// Nada é escondido: só muda quem está olhando.
    public static func view(of state: State, for seat: Seat) -> State {
        var view = state
        view.humanColor = seat == ShogiColor.black.seat ? .black : .white
        return view
    }

    public static func isPredictable(_ move: Move, in view: State) -> Bool { true }
}
