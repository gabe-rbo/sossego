import SuiteCore

/// Mapa: pinte cada região com uma de quatro cores, sem que duas vizinhas fiquem iguais.
public enum MapRules: GameRules {
    public typealias Options = MapOptions
    public typealias State = MapState
    public typealias Move = MapMove

    public static let rulesVersion = 1
    public static let defaultOptions = MapOptions()

    public static func newGame(options: MapOptions, seed: UInt64) throws -> MapState {
        MapState(board: try MapGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos que não mudam nada e mudanças nas regiões já impressas. Cores em conflito são aceitas:
    /// quem as mostra é `MapState.clashes`.
    public static func applying(_ move: MapMove, to state: MapState) -> MapState? {
        func isEditable(_ region: Int) -> Bool { state.colors.indices.contains(region) && state.board.givens[region] == nil }
        var next = state
        switch move {
        case .paint(let region, let color):
            guard isEditable(region) else { return nil }
            next.colors[region] = color
            next.notes[region] = []
            let neighbors = state.board.neighbors[region]
            // Uma cor que não bate com nada apaga a própria anotação das vizinhas.
            if neighbors.allSatisfy({ next.colors[$0] != color }) {
                for other in neighbors { next.notes[other].remove(MapColors(color)) }
            }
        case .erase(let region):
            guard isEditable(region) else { return nil }
            next.colors[region] = nil
            next.notes[region] = []
        case .toggleNote(let region, let color):
            guard isEditable(region), state.colors[region] == nil else { return nil }
            next.notes[region].formSymmetricDifference(MapColors(color))
        case .fillNotes:
            for region in state.colors.indices where state.colors[region] == nil {
                next.notes[region] = state.candidates(of: region)
            }
        case .setNotes(let changes):
            guard Set(changes.map(\.region)).count == changes.count else { return nil }
            for change in changes {
                guard isEditable(change.region), state.colors[change.region] == nil,
                      MapColors.all.isSuperset(of: change.colors)
                else { return nil }
                next.notes[change.region] = change.colors
            }
        }
        return next == state ? nil : next
    }

    public static func status(of state: MapState) -> GameStatus { state.isSolved ? .finished(.solved) : .playing }
}

// MARK: Opções

public enum MapSize: Int, CaseIterable, Codable, Sendable {
    case small = 15, medium = 25, large = 40

    public var title: String { "\(rawValue) regiões" }

    var paper: GridSize {
        switch self {
        case .small: GridSize(rows: 10, columns: 15)
        case .medium: GridSize(rows: 13, columns: 20)
        case .large: GridSize(rows: 16, columns: 25)
        }
    }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum MapDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta achar uma região cujas vizinhas já têm três cores.
    case easy
    /// Também é preciso ver regiões vizinhas que dividem entre si as mesmas cores.
    case medium
    /// Também é preciso supor uma única cor e seguir as consequências diretas até um absurdo.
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

public struct MapOptions: Codable, Hashable, Sendable {
    public var size: MapSize
    public var difficulty: MapDifficulty

    public init(size: MapSize = .small, difficulty: MapDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public struct MapState: Equatable, Sendable {
    public let board: MapBoard
    /// Por região, com as cores impressas.
    public internal(set) var colors: [MapColor?]
    /// Anotações do jogador, só nas regiões sem cor.
    public internal(set) var notes: [MapColors]

    public init(board: MapBoard) {
        self.board = board
        colors = board.givens
        notes = Array(repeating: [], count: board.regionCount)
    }

    /// `nil` se algo não combina com o mapa.
    public init?(board: MapBoard, colors: [MapColor?], notes: [MapColors]? = nil) {
        let notes = notes ?? Array(repeating: [], count: board.regionCount)
        guard colors.count == board.regionCount, notes.count == board.regionCount,
              zip(board.givens, colors).allSatisfy({ $0 == nil || $0 == $1 }),
              zip(colors, notes).allSatisfy({ $0 == nil || $1.isEmpty }),
              notes.allSatisfy(MapColors.all.isSuperset)
        else { return nil }
        self.board = board
        self.colors = colors
        self.notes = notes
    }

    /// As cores que nenhuma vizinha tem.
    public func candidates(of region: Int) -> MapColors {
        board.neighbors[region].reduce(into: .all) { result, other in
            if let color = colors[other] { result.remove(MapColors(color)) }
        }
    }

    /// Regiões da mesma cor de alguma vizinha.
    public var clashes: Set<Int> {
        Set(colors.indices.filter { region in
            colors[region] != nil && board.neighbors[region].contains { colors[$0] == colors[region] }
        })
    }

    public var isSolved: Bool { !colors.contains(nil) && clashes.isEmpty }
}

extension MapState: Codable {
    private enum CodingKeys: CodingKey { case board, colors, notes }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let state = MapState(
            board: try container.decode(MapBoard.self, forKey: .board),
            colors: try container.decode([MapColor?].self, forKey: .colors),
            notes: try container.decode([MapColors].self, forKey: .notes))
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .colors, in: container, debugDescription: "As cores não combinam com o mapa.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board, forKey: .board)
        try container.encode(colors, forKey: .colors)
        try container.encode(notes, forKey: .notes)
    }
}

// MARK: Jogada

public enum MapMove: Codable, Equatable, Sendable {
    public struct Note: Codable, Equatable, Sendable {
        public let region: Int
        public let colors: MapColors

        public init(region: Int, colors: MapColors) {
            self.region = region
            self.colors = colors
        }
    }

    case paint(region: Int, color: MapColor)
    /// Tira a cor e as anotações da região.
    case erase(region: Int)
    case toggleNote(region: Int, color: MapColor)
    /// Anota em todas as regiões sem cor as que nenhuma vizinha tem.
    case fillNotes
    /// Troca as anotações de algumas regiões. É como a dica mostra o que foi descartado.
    case setNotes([Note])
}
