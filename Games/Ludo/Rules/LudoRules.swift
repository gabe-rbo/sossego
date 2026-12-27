import SuiteCore

public enum LudoRules: MultiplayerRules {
    public static let rulesVersion = 1
    public typealias Options = LudoOptions
    public typealias State = LudoState
    public typealias Observation = LudoState

    public enum Move: Codable, Equatable, Hashable, Sendable {
        case roll
        /// Anda com uma peça, de 0 a 3, de quem `State.mover` diz.
        case advance(Int)
    }

    public static let defaultOptions = LudoOptions.traditional

    public static func newGame(options: Options, seed: UInt64) -> State {
        var random = SeededGenerator(seed: seed)
        let options = options.valid
        let starter = random.int(below: options.players)
        return LudoState(board: LudoBoard(options: options), turn: LudoTurn(seat: starter), random: random)
    }

    public static func applying(_ move: Move, to state: State) -> State? { state.applying(move) }

    public static func status(of state: State) -> GameStatus {
        state.winners.isEmpty ? .playing : .finished(.won(by: state.winners.map(Seat.init)))
    }

    public static func seatToMove(in state: State) -> Seat? { state.winners.isEmpty ? Seat(state.turn.seat) : nil }

    /// Tudo está na mesa, menos os próximos dados.
    public static func observation(of state: State, for seat: Seat) -> State { state.withoutLuck }

    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool { move == .roll }
}

public struct LudoState: Codable, Equatable, Sendable {
    public struct Trace: Codable, Equatable, Sendable {
        public struct Capture: Codable, Equatable, Hashable, Sendable {
            public let seat, piece: Int
        }

        public let seat, piece: Int
        public let from, to: Int
        public let die: Int
        public let captures: [Capture]

        /// As casas pisadas, da saída à chegada, com a volta de quem passou do fim.
        public var path: [Int] {
            if from == 0 { return [0, to] }
            return (0...die).map { from + $0 }.map { $0 > LudoBoard.goal ? 2 * LudoBoard.goal - $0 : $0 }
        }
    }

    public struct Roll: Codable, Equatable, Sendable {
        public let seat, die: Int
        /// Havia o que mover.
        public let isUsed: Bool
    }

    public private(set) var board: LudoBoard
    public private(set) var turn: LudoTurn
    /// O dado a usar, ou `nil` se é hora de lançar.
    public private(set) var die: Int?
    /// O último lançamento de todos.
    public private(set) var lastRoll: Roll?
    /// Lançamentos até aqui.
    public private(set) var rollCount = 0
    /// O que andou com o último dado. Some no lançamento seguinte.
    public private(set) var trace: Trace?
    public private(set) var winners: [Int] = []
    /// De quem é este Mac, na partida contra o computador e em sala.
    public internal(set) var viewer = 0
    var random: SeededGenerator

    init(board: LudoBoard, turn: LudoTurn, random: SeededGenerator) {
        self.board = board
        self.turn = turn
        self.random = random
    }

    /// Uma posição qualquer, com as casas de cada lugar. `nil` se for impossível.
    public init?(options: LudoOptions, steps: [[Int]], seat: Int, seed: UInt64 = 1) {
        guard let board = LudoBoard(options: options, steps: steps), (0..<options.players).contains(seat),
              !(0..<options.players).contains(where: board.hasWon) else { return nil }
        self.init(board: board, turn: LudoTurn(seat: seat), random: SeededGenerator(seed: seed))
    }

    public var options: LudoOptions { board.options }
    /// De quem são as peças que andam agora.
    public var mover: Int { board.mover(for: turn.seat) }

    /// As peças que podem andar com o dado, uma só de cada casa.
    public var movable: [Int] {
        guard let die, winners.isEmpty else { return [] }
        let mask = board.movable(mover, die: die)
        return (0..<board.pieces).filter { mask >> UInt8($0) & 1 == 1 }
    }

    public func target(of piece: Int) -> Int? {
        guard let die, movable.contains(piece) else { return nil }
        return board.landing(mover, from: board[mover, piece], die: die)
    }

    /// A mesma mesa com o gerador trocado por um fixo.
    var withoutLuck: LudoState {
        var state = self
        state.random = SeededGenerator(seed: 0)
        return state
    }

    func applying(_ move: LudoRules.Move) -> LudoState? {
        guard winners.isEmpty else { return nil }
        switch move {
        case .roll:
            guard die == nil else { return nil }
            var next = self
            return next.land(on: next.random.int(below: 6) + 1)
        case .advance(let piece):
            guard let die, let target = target(of: piece) else { return nil }
            return advancing(piece, to: target, die: die)
        }
    }

    /// Como `roll`, com o dado escolhido, para os testes.
    func rolling(_ die: Int) -> LudoState {
        var next = self
        return next.land(on: die)
    }

    private mutating func land(on value: Int) -> LudoState {
        let seat = turn.seat
        rollCount += 1
        trace = nil
        let isUsed = turn.rolled(value, on: board) != 0
        die = isUsed ? value : nil
        lastRoll = Roll(seat: seat, die: value, isUsed: isUsed)
        return self
    }

    private func advancing(_ piece: Int, to target: Int, die: Int) -> LudoState {
        var next = self
        let mover = mover, from = board[mover, piece]
        next.board.advance(mover, piece, to: target)
        var captures: [Trace.Capture] = []
        for seat in 0..<options.players where seat != mover {
            for victim in 0..<options.pieces where next.board[seat, victim] != board[seat, victim] {
                captures.append(.init(seat: seat, piece: victim))
            }
        }
        next.trace = Trace(seat: mover, piece: piece, from: from, to: target, die: die, captures: captures)
        next.die = nil
        if next.board.hasWon(mover) {
            next.winners = (0..<options.players).filter { board.areAllies(mover, $0) }
        } else {
            next.turn.moved(die: die, captured: !captures.isEmpty, arrived: target == LudoBoard.goal, on: next.board)
        }
        return next
    }
}

extension LudoBoard: Codable {
    private struct Record: Codable {
        let options: LudoOptions
        let steps: [[Int]]
    }

    public init(from decoder: any Decoder) throws {
        let record = try Record(from: decoder)
        guard let board = LudoBoard(options: record.options, steps: record.steps) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Posição impossível"))
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws { try Record(options: options, steps: list).encode(to: encoder) }
}
