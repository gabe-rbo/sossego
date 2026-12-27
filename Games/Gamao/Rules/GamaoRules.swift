import SuiteCore

/// Gamão, em partidas de um ou mais pontos, com ou sem o dado de dobrar.
public enum GamaoRules: MultiplayerRules {
    public typealias State = GamaoState

    /// Como a partida é contada.
    public struct Scoring: Codable, Hashable, Sendable {
        /// Pontos para vencer a partida.
        public var target: Int
        /// Gammon vale 2 e backgammon vale 3. Sem isto, toda vitória vale 1.
        public var countsGammons: Bool
        /// O dado de dobrar está em jogo.
        public var usesCube: Bool
        /// Quando alguém chega a um ponto da vitória, o jogo seguinte é sem dobrar.
        public var usesCrawford: Bool

        public init(target: Int = 1, countsGammons: Bool = true, usesCube: Bool = false, usesCrawford: Bool = true) {
            self.target = target
            self.countsGammons = countsGammons
            self.usesCube = usesCube
            self.usesCrawford = usesCrawford
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var scoring: Scoring
        public var opponent: Opponent

        public init(scoring: Scoring = Scoring(), opponent: Opponent = .computer(.casual)) {
            self.scoring = scoring
            self.opponent = opponent
        }
    }

    public enum Move: Codable, Hashable, Sendable {
        case roll
        case step(GamaoStep)
        /// Passa a vez, depois de usar os dados ou se não há jogada.
        case endTurn
        case double
        case accept
        case decline
        /// Começa o próximo jogo da partida.
        case nextGame
    }

    public struct InvalidOptions: Error {}

    public static let targets = [1, 3, 5, 7, 11]
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> GamaoState {
        guard targets.contains(options.scoring.target) else { throw InvalidOptions() }
        return GamaoState(scoring: options.scoring, opponent: options.opponent, random: SeededGenerator(seed: seed))
    }

    public static func applying(_ move: Move, to state: GamaoState) -> GamaoState? { state.applying(move) }

    public static func status(of state: GamaoState) -> GameStatus {
        state.winner.map { .finished(.won(by: [$0.seat])) } ?? .playing
    }

    /// Os dados e as respostas do adversário não estavam à vista antes.
    public static func reveals(_ move: Move, from old: GamaoState, to new: GamaoState) -> Bool {
        switch move {
        case .roll, .nextGame, .accept, .decline: true
        case .step, .endTurn, .double: false
        }
    }

    public static func seatToMove(in state: GamaoState) -> Seat? {
        guard state.winner == nil else { return nil }
        switch state.phase {
        case .rolling, .moving: return state.turn.seat
        case .doubled: return state.turn.opposite.seat
        // Quem passa para o próximo jogo é a pessoa, depois de ver o resultado.
        case .between: return GamaoPlayer.light.seat
        }
    }

    public static func observation(of state: GamaoState, for seat: Seat) -> GamaoObservation {
        GamaoObservation(
            board: state.board, turn: state.turn, phase: state.phase, remaining: state.remaining, cube: state.cube,
            cubeOwner: state.cubeOwner, canDouble: state.canDouble, score: state.score, scoring: state.scoring)
    }
}

/// Tudo o que está à vista na mesa. O gerador que decide os próximos dados fica de fora.
public struct GamaoObservation: Hashable, Sendable {
    public let board: GamaoBoard
    public let turn: GamaoPlayer
    public let phase: GamaoState.Phase
    public let remaining: [Int]
    public let cube: Int
    public let cubeOwner: GamaoPlayer?
    public let canDouble: Bool
    public let score: [Int]
    public let scoring: GamaoRules.Scoring
}

public struct GamaoState: Codable, Equatable, Sendable {
    public enum Phase: Codable, Hashable, Sendable {
        /// Antes de rolar: é a hora de dobrar.
        case rolling
        case moving
        /// Quem tem a vez dobrou e o outro lado responde.
        case doubled
        /// Um jogo acabou e a partida continua.
        case between
    }

    public struct GameEnd: Codable, Hashable, Sendable {
        public enum Kind: Int, Codable, Sendable {
            case declined = 0
            case single, gammon, backgammon
        }

        public let winner: GamaoPlayer
        public let kind: Kind
        public let points: Int
    }

    /// Um passo já feito, para mostrar na tela.
    public struct Trace: Codable, Hashable, Sendable {
        public let player: GamaoPlayer
        public let step: GamaoStep
        public let isHit: Bool
    }

    public let scoring: GamaoRules.Scoring
    public let opponent: Opponent
    public internal(set) var board = GamaoBoard.start
    public internal(set) var turn = GamaoPlayer.light
    public internal(set) var phase = Phase.moving
    /// Os dois dados na mesa, na ordem em que caíram. Vazio antes de rolar.
    public internal(set) var dice: [Int] = []
    /// Os que ainda não foram usados. Dados iguais valem quatro.
    public internal(set) var remaining: [Int] = []
    /// Passos desta vez ou, antes de rolar, da vez anterior.
    public internal(set) var trace: [Trace] = []
    public internal(set) var cube = 1
    /// Quem pode dobrar, ou `nil` se os dois podem.
    public internal(set) var cubeOwner: GamaoPlayer?
    /// Pontos das claras e das escuras.
    public internal(set) var score = [0, 0]
    /// Este é o jogo sem dobrar da regra de Crawford, ou ela já passou.
    public internal(set) var isCrawford = false
    private var hadCrawford = false
    /// Como acabou o último jogo.
    public internal(set) var lastEnd: GameEnd?
    /// O jogo acabou de começar e os dados decidiram quem sai.
    public internal(set) var isOpening = false
    var random: SeededGenerator

    init(scoring: GamaoRules.Scoring, opponent: Opponent, random: SeededGenerator) {
        self.scoring = scoring
        self.opponent = opponent
        self.random = random
        startGame()
    }

    /// Uma posição montada, para testes. `dice` vazio é antes de rolar.
    init(board: GamaoBoard, turn: GamaoPlayer, dice: [Int], scoring: GamaoRules.Scoring = .init(), score: [Int] = [0, 0],
         cube: Int = 1, cubeOwner: GamaoPlayer? = nil, seed: UInt64 = 1) {
        self.init(scoring: scoring, opponent: .person, random: SeededGenerator(seed: seed))
        self.board = board
        self.turn = turn
        self.score = score
        self.cube = cube
        self.cubeOwner = cubeOwner
        isOpening = false
        setDice(dice)
        phase = dice.isEmpty ? .rolling : .moving
    }

    /// O lugar do computador, ou `nil` numa partida entre duas pessoas. A pessoa joga sempre com as claras.
    public var computerSeat: Seat? { opponent.level == nil ? nil : GamaoPlayer.dark.seat }

    public var winner: GamaoPlayer? { GamaoPlayer.allCases.first { score[$0.seat.index] >= scoring.target } }

    /// Passos legais agora. Vazio também quando os dados acabaram.
    public var legalSteps: [GamaoStep] {
        phase == .moving && winner == nil ? board.duel(for: turn).legalSteps(remaining) : []
    }

    /// Quem tem a vez pode dobrar antes de rolar.
    public var canDouble: Bool {
        phase == .rolling && winner == nil && scoring.usesCube && !isCrawford && cubeOwner != turn.opposite && cube < 64
            // Dobrar sem precisar dos pontos só ajudaria o adversário.
            && score[turn.seat.index] + cube < scoring.target
    }

    public var legalMoves: [GamaoRules.Move] {
        guard winner == nil else { return [] }
        switch phase {
        case .rolling: return canDouble ? [.roll, .double] : [.roll]
        case .doubled: return [.accept, .decline]
        case .between: return [.nextGame]
        case .moving:
            let steps = legalSteps
            return steps.isEmpty ? [.endTurn] : steps.map(GamaoRules.Move.step)
        }
    }

    func applying(_ move: GamaoRules.Move) -> GamaoState? {
        guard legalMoves.contains(move) else { return nil }
        var next = self
        switch move {
        case .roll:
            next.setDice([next.random.int(below: 6) + 1, next.random.int(below: 6) + 1])
            next.phase = .moving
            next.trace = []
        case .step(let step):
            next.trace.append(Trace(player: turn, step: step, isHit: board.hits(step, by: turn)))
            let duel = board.duel(for: turn).after(step.from, step.die)
            next.board = GamaoBoard(duel, for: turn)
            next.remaining.remove(at: remaining.firstIndex(of: step.die)!)
            let points = duel.winPoints
            if points > 0 {
                let value = scoring.countsGammons ? points : 1
                next.finishGame(GameEnd(
                    winner: turn, kind: GameEnd.Kind(rawValue: points)!, points: value * cube))
            }
        case .endTurn:
            next.turn = turn.opposite
            next.phase = .rolling
            next.dice = []
            next.remaining = []
            next.isOpening = false
        case .double:
            next.phase = .doubled
        case .accept:
            next.cube *= 2
            next.cubeOwner = turn.opposite
            next.phase = .rolling
        case .decline:
            next.finishGame(GameEnd(winner: turn, kind: .declined, points: cube))
        case .nextGame:
            next.startGame()
        }
        return next
    }

    private mutating func setDice(_ values: [Int]) {
        dice = values
        remaining = values.count == 2 && values[0] == values[1] ? values + values : values.sorted(by: >)
    }

    /// Cada lado rola um dado; o maior começa com os dois. Iguais, rolam de novo.
    private mutating func startGame() {
        board = .start
        cube = 1
        cubeOwner = nil
        trace = []
        phase = .moving
        isOpening = true
        var roll = [0, 0]
        repeat { roll = [random.int(below: 6) + 1, random.int(below: 6) + 1] } while roll[0] == roll[1]
        setDice(roll)
        turn = roll[0] > roll[1] ? .light : .dark
        isCrawford = scoring.usesCube && scoring.usesCrawford && !hadCrawford && scoring.target > 1
            && score.contains(scoring.target - 1)
        if isCrawford { hadCrawford = true }
    }

    private mutating func finishGame(_ end: GameEnd) {
        lastEnd = end
        score[end.winner.seat.index] += end.points
        phase = .between
        remaining = []
    }
}
