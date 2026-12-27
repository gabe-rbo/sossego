import SuiteCore

/// Go com contagem por área, como nas regras chinesas: pedras vivas mais o território que cercam. Suicídio é proibido
/// e nenhuma posição do tabuleiro pode se repetir.
public enum GoRules: MultiplayerRules {
    public typealias State = GoState

    public enum ColorChoice: String, CaseIterable, Codable, Hashable, Sendable {
        case black, white, random

        public var name: String {
            switch self {
            case .black: "Pretas"
            case .white: "Brancas"
            case .random: "Sortear"
            }
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var side: Int
        /// Pontos dados às brancas por jogarem depois, em meios pontos. Com vantagem vale sempre meio ponto.
        public var komi: Int
        /// Pedras pretas já postas no começo; com elas, as brancas saem. Zero é partida igual.
        public var handicap: Int
        public var opponent: Opponent
        /// Pedras da pessoa. Só importa contra o computador.
        public var humanColor: ColorChoice

        public init(side: Int = 9, komi: Int = 15, handicap: Int = 0, opponent: Opponent = .computer(.casual),
                    humanColor: ColorChoice = .black) {
            self.side = side
            self.komi = komi
            self.handicap = handicap
            self.opponent = opponent
            self.humanColor = humanColor
        }
    }

    public enum Move: Codable, Hashable, Sendable {
        case play(GridPoint)
        case pass
        case resign
        /// Na contagem: troca um grupo entre vivo e morto.
        case toggleDead(GridPoint)
        /// Na contagem: aceita o resultado.
        case accept
        /// Na contagem: volta a jogar, para resolver no tabuleiro o que está vivo.
        case resume
    }

    public struct InvalidOptions: Error {}

    public static let sides = [9, 13, 19]
    /// Em meios pontos.
    public static let komis = [1, 11, 13, 15]
    public static func maxHandicap(side: Int) -> Int { side == 9 ? 5 : 9 }
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> GoState {
        guard sides.contains(options.side), komis.contains(options.komi), options.handicap != 1,
              (0...maxHandicap(side: options.side)).contains(options.handicap) else { throw InvalidOptions() }
        var random = SeededGenerator(seed: seed)
        let color: GoColor = switch (options.opponent, options.humanColor) {
        case (.person, _), (_, .black): .black
        case (_, .white): .white
        case (_, .random): random.chance(1, in: 2) ? .black : .white
        }
        return GoState(options: options, humanColor: color)
    }

    public static func applying(_ move: Move, to state: GoState) -> GoState? { state.applying(move) }

    public static func status(of state: GoState) -> GameStatus {
        guard state.phase == .over else { return .playing }
        return .finished(state.winner.map { .won(by: [$0.seat]) } ?? .draw)
    }

    /// Na contagem, quem decide é a pessoa.
    public static func seatToMove(in state: GoState) -> Seat? {
        switch state.phase {
        case .playing: state.turn.seat
        case .counting: state.humanColor.seat
        case .over: nil
        }
    }

    /// Nada é escondido.
    public static func observation(of state: GoState, for seat: Seat) -> GoState { state }

    /// Os pontos marcados do tabuleiro, onde ficam as pedras de vantagem.
    public static func starPoints(side: Int) -> [GridPoint] {
        let edge = side == 9 ? 2 : 3, middle = side / 2, far = side - 1 - edge
        let corners = [GridPoint(edge, far), GridPoint(far, edge), GridPoint(far, far), GridPoint(edge, edge)]
        let center = GridPoint(middle, middle)
        guard side > 9 else { return corners + [center] }
        return corners + [center, GridPoint(middle, edge), GridPoint(middle, far), GridPoint(edge, middle),
                          GridPoint(far, middle)]
    }

    static func handicapPoints(side: Int, count: Int) -> [GridPoint] {
        let stars = starPoints(side: side)
        let (corners, center, sides) = (stars.prefix(4), stars[4], stars.dropFirst(5))
        switch count {
        case 0...4: return Array(corners.prefix(count))
        case 5, 7, 9: return Array(corners + [center] + sides.prefix(count - 5))
        default: return Array(corners + sides.prefix(count - 4))
        }
    }
}

public struct GoState: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case playing
        /// Os dois passaram: falta dizer quais grupos estão mortos.
        case counting
        case over
    }

    public let options: GoRules.Options
    /// Cor da pessoa contra o computador, já sorteada. Entre duas pessoas é sempre a preta.
    public internal(set) var humanColor: GoColor
    public private(set) var board: GoBoard
    public private(set) var turn = GoColor.black
    public private(set) var phase = Phase.playing
    /// Pedras que cada cor capturou: pretas e brancas.
    public private(set) var captures = [0, 0]
    public private(set) var lastMove: GridPoint?
    /// Quem acabou de passar.
    public private(set) var passed: GoColor?
    public private(set) var moveCount = 0
    /// Pedras dadas como mortas na contagem.
    public private(set) var dead: Set<GridPoint> = []
    public private(set) var resigned: GoColor?
    /// Todas as posições que já apareceram.
    private(set) var seen: [UInt64]

    init(options: GoRules.Options, humanColor: GoColor) {
        self.options = options
        self.humanColor = humanColor
        board = GoBoard(side: options.side)
        for point in GoRules.handicapPoints(side: options.side, count: options.handicap) { board.set(point, .black) }
        if options.handicap > 0 { turn = .white }
        seen = [board.key]
    }

    /// Uma posição montada, para testes.
    init(board: GoBoard, turn: GoColor, komi: Int = 15) {
        self.init(options: .init(side: board.side, komi: komi, opponent: .person), humanColor: .black)
        self.board = board
        self.turn = turn
        seen = [board.key]
    }

    public var computerSeat: Seat? { options.opponent.level == nil ? nil : humanColor.opposite.seat }
    /// Em meios pontos.
    public var komi: Int { options.handicap > 0 ? 1 : options.komi }

    /// De quem é cada ponto, por linhas, sem as pedras mortas.
    public func owners() -> [GoColor?] { board.removing(dead).owners() }

    /// Pontos de cada cor em meios pontos, com o komi nas brancas.
    public var score: (black: Int, white: Int) {
        let owners = owners()
        return (owners.count { $0 == .black } * 2, owners.count { $0 == .white } * 2 + komi)
    }

    public var winner: GoColor? {
        guard phase == .over else { return nil }
        if let resigned { return resigned.opposite }
        let score = score
        return score.black == score.white ? nil : score.black > score.white ? .black : .white
    }

    public func canPlay(at point: GridPoint) -> Bool { placing(at: point) != nil }

    /// O motivo de um ponto vazio estar proibido é a repetição, e não o suicídio.
    public func isRepetition(at point: GridPoint) -> Bool {
        phase == .playing && board.playing(turn, at: point) != nil && !canPlay(at: point)
    }

    private func placing(at point: GridPoint) -> (board: GoBoard, captured: [GridPoint])? {
        guard phase == .playing, let next = board.playing(turn, at: point), !seen.contains(next.board.key) else { return nil }
        return next
    }

    func applying(_ move: GoRules.Move) -> GoState? {
        var next = self
        switch move {
        case .play(let point):
            guard let placed = placing(at: point) else { return nil }
            next.board = placed.board
            next.captures[turn.seat.index] += placed.captured.count
            next.seen.append(placed.board.key)
            next.lastMove = point
            next.passed = nil
            next.turn = turn.opposite
            next.moveCount += 1
        case .pass:
            guard phase == .playing else { return nil }
            next.turn = turn.opposite
            next.lastMove = nil
            next.moveCount += 1
            if passed == turn.opposite {
                next.phase = .counting
                next.dead = GoJudge.deadStones(on: board)
            }
            next.passed = turn
        case .resign:
            guard phase == .playing else { return nil }
            next.resigned = turn
            next.phase = .over
        case .toggleDead(let point):
            guard phase == .counting, board.size.contains(point), let color = board.color(at: point) else { return nil }
            // Um território cercado morre ou vive junto: vão todas as pedras da mesma cor que se alcançam pelo vazio.
            let region = board.reach(from: point, color)
            if dead.contains(point) { next.dead.subtract(region) } else { next.dead.formUnion(region) }
        case .accept:
            guard phase == .counting else { return nil }
            next.phase = .over
        case .resume:
            guard phase == .counting else { return nil }
            next.phase = .playing
            next.dead = []
            next.passed = nil
        }
        return next
    }
}

extension GoBoard {
    /// As pedras desta cor que se ligam a esta passando só por casas vazias ou da mesma cor.
    func reach(from start: GridPoint, _ color: GoColor) -> Set<GridPoint> {
        var seen: Set<GridPoint> = [start], queue = [start]
        while let point = queue.popLast() {
            for near in size.neighbors(of: point) where self.color(at: near) != color.opposite && seen.insert(near).inserted {
                queue.append(near)
            }
        }
        return seen.filter { self.color(at: $0) == color }
    }
}
