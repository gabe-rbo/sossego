import SuiteCore

/// Trilhos (Tracks): ligue a entrada à saída com uma linha só. O número de cada fileira diz quantas casas dela têm trilho.
public enum TracksRules: GameRules {
    public typealias Options = TracksOptions
    public typealias State = TracksState
    public typealias Move = TracksMove

    public static let rulesVersion = 1
    public static let defaultOptions = TracksOptions()

    public static func newGame(options: TracksOptions, seed: UInt64) throws -> TracksState {
        TracksState(board: try TracksGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada e lugares repetidos, inexistentes ou impressos.
    /// Trilhos que contrariam as regras são aceitos: quem mostra o erro é `TracksAnalysis`.
    public static func applying(_ move: TracksMove, to state: TracksState) -> TracksState? {
        var next = state, visited: Set<Int> = []
        for change in move.changes {
            guard state.marks.indices.contains(change.place), !state.isGiven(change.place), visited.insert(change.place).inserted
            else { return nil }
            next.marks[change.place] = change.mark
        }
        return next == state ? nil : next
    }

    public static func status(of state: TracksState) -> GameStatus {
        TracksAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum TracksSize: Int, CaseIterable, Codable, Sendable {
    case small = 6, medium = 8, large = 10

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum TracksDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar uma casa, um trecho ou a conta de uma fileira de cada vez.
    case easy
    /// Também é preciso ver o que a conta de uma fileira, ou a do tabuleiro inteiro, não deixa ligar.
    case medium
    /// Também é preciso supor um trilho, ou a falta dele, e seguir as consequências diretas até um absurdo.
    /// Nunca se faz uma suposição dentro de outra.
    case hard

    public var title: String {
        switch self {
        case .easy: "Fácil"
        case .medium: "Médio"
        case .hard: "Difícil"
        }
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

public struct TracksOptions: Codable, Hashable, Sendable {
    public var size: TracksSize
    public var difficulty: TracksDifficulty

    public init(size: TracksSize = .small, difficulty: TracksDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public enum TracksMark: Character, CaseIterable, Sendable {
    case empty = "."
    /// Em uma passagem, um trilho. Em uma casa, a anotação de que algum trilho passa por ela.
    case track = "#"
    /// Anotação do jogador: aqui não passa trilho. Não influi na vitória.
    case blocked = "x"
}

public struct TracksState: Equatable, Sendable {
    public let board: TracksBoard
    /// Primeiro as passagens, depois as casas. Só os trilhos das passagens valem para a vitória.
    public fileprivate(set) var marks: [TracksMark]

    public init(board: TracksBoard) {
        self.board = board
        marks = Self.printed(on: board).map { $0 ?? .empty }
    }

    /// Falha se as marcas não respeitam os trechos impressos.
    public init?(board: TracksBoard, marks: [TracksMark]) {
        let printed = Self.printed(on: board)
        guard marks.count == printed.count, zip(marks, printed).allSatisfy({ $1 == nil || $0 == $1 }) else { return nil }
        self.board = board
        self.marks = marks
    }

    public func place(ofCell cell: GridPoint) -> Int { board.edgeCount + board.size.index(cell) }

    /// Se o lugar pertence a um trecho impresso.
    public func isGiven(_ place: Int) -> Bool {
        if place >= board.edgeCount { return board.givens[place - board.edgeCount] != nil }
        let (a, b) = board.ends(of: place)
        return board.givens[board.size.index(a)] != nil || board.givens[board.size.index(b)] != nil
    }

    /// O que os trechos impressos já decidem.
    static func printed(on board: TracksBoard) -> [TracksMark?] {
        var marks: [TracksMark?] = Array(repeating: nil, count: board.edgeCount + board.size.count)
        for (index, piece) in board.givens.enumerated() {
            guard let piece else { continue }
            marks[board.edgeCount + index] = .track
            for direction in GridDirection.allCases {
                if let edge = board.edge(from: board.size.point(index), direction) {
                    marks[edge] = piece.directions.contains(direction) ? .track : .blocked
                }
            }
        }
        return marks
    }

    /// Por onde o trilho sai da casa, com a entrada e a saída do tabuleiro.
    public func directions(at cell: GridPoint) -> Set<GridDirection> {
        Set(GridDirection.allCases.filter { direction in
            board.edge(from: cell, direction).map { marks[$0] == .track } ?? board.isGate(cell, direction)
        })
    }
}

/// As marcas são salvas como um texto só, linha por linha.
extension TracksState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap(TracksMark.init)
        guard marks.count == text.count, let state = TracksState(board: try container.decode(TracksBoard.self, forKey: .board), marks: marks)
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .marks, in: container, debugDescription: "As marcas não combinam com o tabuleiro.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board, forKey: .board)
        try container.encode(String(marks.map(\.rawValue)), forKey: .marks)
    }
}

// MARK: Jogada

/// Um clique ou um arrasto inteiro, desfeito de uma vez.
public struct TracksMove: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        /// O índice em `TracksState.marks`.
        public let place: Int
        public let mark: TracksMark

        public init(place: Int, mark: TracksMark) {
            self.place = place
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: TracksMark, at place: Int) { changes = [Change(place: place, mark: mark)] }
}

extension TracksMark: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard text.count == 1, let mark = TracksMark(rawValue: text.first!) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Marca desconhecida.")
        }
        self = mark
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(String(rawValue))
    }
}

// MARK: O que a interface mostra

/// Calcule uma vez por posição e reutilize.
public struct TracksAnalysis: Equatable, Sendable {
    public enum LineStatus: Equatable, Sendable {
        case pending
        /// Tem exatamente o número pedido.
        case satisfied
        case tooMany
        /// As casas sem anotação já não bastam.
        case notEnoughRoom

        public var isViolated: Bool { self == .tooMany || self == .notEnoughRoom }
    }

    /// Primeiro as linhas, depois as colunas.
    public let lines: [LineStatus]
    /// Casas com mais de dois trilhos, ou com trilho e a anotação de que não há.
    public let knots: Set<GridPoint>
    /// Casas em um círculo fechado.
    public let loops: Set<GridPoint>
    /// Casas com algum trilho.
    public let trackCount: Int
    public let isSolved: Bool

    public init(of state: TracksState) {
        let board = state.board
        var ways: [GridPoint: Set<GridDirection>] = [:]
        for cell in board.size.points { ways[cell] = state.directions(at: cell) }
        func note(_ cell: GridPoint) -> TracksMark { state.marks[state.place(ofCell: cell)] }

        lines = (0..<board.lineCount).map { line in
            let cells = board.cells(ofLine: line).map(board.size.point), clue = board.clue(ofLine: line)
            let tracks = cells.count { !ways[$0]!.isEmpty || note($0) == .track }
            let free = cells.count { ways[$0]!.isEmpty && note($0) == .empty }
            return tracks == clue ? .satisfied : tracks > clue ? .tooMany : tracks + free < clue ? .notEnoughRoom : .pending
        }
        let laid = board.size.points.filter { !ways[$0]!.isEmpty }
        knots = Set(laid.filter { ways[$0]!.count > 2 || note($0) == .blocked })

        // Tira as pontas soltas até sobrarem só os círculos. As casas de entrada e saída contam como pontas.
        var left = Set(laid), degree = ways.mapValues { directions in directions.count }
        for gate in [board.entry, board.exit] { degree[gate]! -= 1 }
        var queue = laid.filter { degree[$0]! < 2 }
        while let cell = queue.popLast() {
            guard left.remove(cell) != nil else { continue }
            for direction in ways[cell]! {
                let next = cell.moved(direction)
                guard left.contains(next) else { continue }
                degree[next]! -= 1
                if degree[next]! < 2 { queue.append(next) }
            }
        }
        loops = left
        trackCount = laid.count

        // Do começo ao fim, sem deixar trilho de fora.
        var cell = board.entry, from = GridDirection.left, visited: Set<GridPoint> = []
        while board.size.contains(cell), ways[cell]!.count == 2, visited.insert(cell).inserted {
            from = ways[cell]!.first { $0 != from }!
            cell = cell.moved(from)
            from = from.opposite
        }
        let arrived = cell == board.exit.moved(.up) && from == .down
        isSolved = arrived && visited.count == laid.count && knots.isEmpty
            && (0..<board.lineCount).allSatisfy { line in
                board.cells(ofLine: line).count { visited.contains(board.size.point($0)) } == board.clue(ofLine: line)
            }
    }
}
