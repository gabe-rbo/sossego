import SuiteCore

/// Dobra: as peças deslizam juntas e duas iguais viram uma com o dobro do valor.
public enum DobraRules: GameRules {
    public typealias Options = DobraOptions
    public typealias State = DobraState
    public typealias Move = GridDirection

    public static let rulesVersion = 1
    public static let defaultOptions = DobraOptions()

    public static func newGame(options: DobraOptions, seed: UInt64) throws -> DobraState {
        var state = DobraState(side: options.side, goal: options.goalExponent, random: SeededGenerator(seed: seed))
        state.spawn()
        state.spawn()
        return state
    }

    /// Uma direção em que nada anda nem se junta não é jogada. Toda jogada faz nascer uma peça nova.
    public static func applying(_ move: GridDirection, to state: DobraState) -> DobraState? {
        var next = state
        guard next.slide(move) else { return nil }
        next.spawn()
        return next
    }

    /// Atingir a meta não encerra: a partida segue até travar, e aí conta como vitória.
    public static func status(of state: DobraState) -> GameStatus {
        if state.canMove { return .playing }
        return .finished(state.hasReachedGoal ? .solved : .lost)
    }
}

// MARK: Opções

public enum DobraDifficulty: Int, CaseIterable, Codable, Sendable {
    case easy, medium, hard

    public var title: String {
        switch self {
        case .easy: "Fácil"
        case .medium: "Médio"
        case .hard: "Difícil"
        }
    }
}

public struct DobraOptions: Codable, Hashable, Sendable {
    public static let sides = [3, 4, 5]

    public var side: Int
    /// A meta: quanto maior, mais difícil.
    public var difficulty: DobraDifficulty

    public init(side: Int = 4, difficulty: DobraDifficulty = .hard) {
        self.side = side
        self.difficulty = difficulty
    }

    /// A meta é uma potência de dois, do tamanho do tabuleiro: no 3 × 3 não cabem as mesmas peças.
    public var goalExponent: Int {
        let easy = switch side {
        case 3: 7
        case 5: 11
        default: 9
        }
        return easy + difficulty.rawValue
    }

    public var goal: Int { 1 << goalExponent }
}

// MARK: Posição

public struct DobraTile: Codable, Equatable, Sendable {
    /// Acompanha a peça enquanto ela desliza, para a animação.
    public let id: Int
    /// O valor é dois elevado a isto.
    public internal(set) var exponent: Int

    public var value: Int { 1 << exponent }
}

public struct DobraState: Equatable, Sendable {
    public let side: Int
    public let goal: Int
    /// Linha por linha; `nil` é casa vazia.
    public internal(set) var cells: [DobraTile?]
    public internal(set) var score = 0
    private(set) var nextID = 0
    private var random: SeededGenerator

    init(side: Int, goal: Int, random: SeededGenerator) {
        self.side = side
        self.goal = goal
        self.random = random
        cells = Array(repeating: nil, count: side * side)
    }

    /// Uma posição escrita à mão: um expoente por casa, 0 para vazia. Recusa tamanhos errados.
    public init?(side: Int, exponents: [Int], goal: Int = 11, seed: UInt64 = 0) {
        guard (2...8).contains(side), exponents.count == side * side, (1...40).contains(goal),
              exponents.allSatisfy({ (0...40).contains($0) })
        else { return nil }
        self.init(side: side, goal: goal, random: SeededGenerator(seed: seed))
        for (i, exponent) in exponents.enumerated() where exponent > 0 {
            cells[i] = DobraTile(id: nextID, exponent: exponent)
            nextID += 1
        }
    }

    public var exponents: [Int] { cells.map { $0?.exponent ?? 0 } }
    public var largest: Int { cells.compactMap { $0?.value }.max() ?? 0 }
    public var hasReachedGoal: Bool { cells.contains { ($0?.exponent ?? 0) >= goal } }

    public var canMove: Bool {
        for i in cells.indices {
            guard let tile = cells[i] else { return true }
            if i % side + 1 < side, cells[i + 1]?.exponent == tile.exponent { return true }
            if i + side < cells.count, cells[i + side]?.exponent == tile.exponent { return true }
        }
        return false
    }

    /// As casas de uma linha ou coluna, a começar pela borda para onde as peças vão.
    private func line(_ k: Int, toward direction: GridDirection) -> [Int] {
        (0..<side).map { step in
            switch direction {
            case .left: k * side + step
            case .right: k * side + side - 1 - step
            case .up: step * side + k
            case .down: (side - 1 - step) * side + k
            }
        }
    }

    /// Junta cada linha na direção pedida. Cada peça se junta no máximo uma vez por jogada.
    /// Devolve `false` se nada mudou.
    mutating func slide(_ direction: GridDirection) -> Bool {
        var changed = false
        for k in 0..<side {
            let places = line(k, toward: direction)
            let tiles = places.compactMap { cells[$0] }
            var result: [DobraTile] = []
            var mayMerge = false
            for tile in tiles {
                if mayMerge, result[result.count - 1].exponent == tile.exponent {
                    result[result.count - 1].exponent += 1
                    score += result[result.count - 1].value
                    mayMerge = false
                } else {
                    result.append(tile)
                    mayMerge = true
                }
            }
            for (step, place) in places.enumerated() {
                let tile = step < result.count ? result[step] : nil
                if cells[place] != tile {
                    cells[place] = tile
                    changed = true
                }
            }
        }
        return changed
    }

    /// Uma peça nova em uma casa vazia: 2 em nove de cada dez vezes, senão 4.
    mutating func spawn() {
        let empty = cells.indices.filter { cells[$0] == nil }
        guard let place = random.element(of: empty) else { return }
        cells[place] = DobraTile(id: nextID, exponent: random.chance(1, in: 10) ? 2 : 1)
        nextID += 1
    }
}

extension DobraState: Codable {
    private enum CodingKeys: CodingKey { case side, goal, cells, score, nextID, random }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        side = try container.decode(Int.self, forKey: .side)
        goal = try container.decode(Int.self, forKey: .goal)
        cells = try container.decode([DobraTile?].self, forKey: .cells)
        score = try container.decode(Int.self, forKey: .score)
        nextID = try container.decode(Int.self, forKey: .nextID)
        random = try container.decode(SeededGenerator.self, forKey: .random)
        guard (2...8).contains(side), cells.count == side * side,
              cells.allSatisfy({ $0.map { (1...62).contains($0.exponent) } ?? true })
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .cells, in: container, debugDescription: "Tabuleiro inconsistente.")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(side, forKey: .side)
        try container.encode(goal, forKey: .goal)
        try container.encode(cells, forKey: .cells)
        try container.encode(score, forKey: .score)
        try container.encode(nextID, forKey: .nextID)
        try container.encode(random, forKey: .random)
    }
}
