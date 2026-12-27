import SuiteCore

/// Setas em sequência (Signpost): ligue todas as casas em uma fila só, em que cada seta aponta para a casa seguinte.
public enum SignpostRules: GameRules {
    public typealias Options = SignpostOptions
    public typealias State = SignpostState
    public typealias Move = SignpostMove

    public static let rulesVersion = 1
    public static let defaultOptions = SignpostOptions()

    public static func newGame(options: SignpostOptions, seed: UInt64) throws -> SignpostState {
        SignpostState(board: try SignpostGenerator.board(options: options, seed: seed))
    }

    /// Recusa o que não muda nada, casas para onde a seta não aponta e ligações que fechariam um círculo.
    /// Ligações que contrariam os números são aceitas: quem mostra o erro é `SignpostAnalysis`.
    public static func applying(_ move: SignpostMove, to state: SignpostState) -> SignpostState? {
        var next = state
        switch move {
        case .link(let from, let to):
            guard state.canLink(from, to), state.next[from] != to else { return nil }
            if let previous = state.previous(of: to) { next.next[previous] = nil }
            next.next[from] = to
        case .cut(let cell):
            guard state.next.indices.contains(cell) else { return nil }
            next.next[cell] = nil
        case .isolate(let cell):
            guard state.next.indices.contains(cell) else { return nil }
            next.next[cell] = nil
            if let previous = state.previous(of: cell) { next.next[previous] = nil }
        }
        return next == state ? nil : next
    }

    public static func status(of state: SignpostState) -> GameStatus {
        SignpostAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum SignpostSize: Int, CaseIterable, Codable, Sendable {
    case four = 4, five, six, seven

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum SignpostDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta ver para onde uma seta ainda pode levar, ou de onde se pode chegar a uma casa.
    case easy
    /// Também é preciso contar as casas entre os números conhecidos.
    case medium
    /// Também é preciso experimentar cada destino de uma seta e seguir as consequências diretas até um absurdo.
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

public struct SignpostOptions: Codable, Hashable, Sendable {
    public var size: SignpostSize
    public var difficulty: SignpostDifficulty

    public init(size: SignpostSize = .five, difficulty: SignpostDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public struct SignpostState: Equatable, Sendable {
    public let board: SignpostBoard
    /// A casa que vem depois de cada uma. Nunca há círculos nem duas casas com a mesma seguinte.
    public fileprivate(set) var next: [Int?]

    public init(board: SignpostBoard) {
        self.board = board
        next = Array(repeating: nil, count: board.count)
    }

    /// `nil` se alguma ligação não segue a seta, se repete ou fecha um círculo.
    public init?(board: SignpostBoard, next: [Int?]) {
        self.init(board: board)
        guard next.count == board.count else { return nil }
        for (cell, target) in next.enumerated() {
            guard let target else { continue }
            guard previous(of: target) == nil, canLink(cell, target) else { return nil }
            self.next[cell] = target
        }
    }

    public func previous(of cell: Int) -> Int? { next.firstIndex(of: cell) }

    /// Da primeira à última casa do trecho em que ela está.
    public func chain(of cell: Int) -> [Int] {
        var start = cell
        while let previous = previous(of: start) { start = previous }
        var chain = [start]
        while let next = next[chain.last!] { chain.append(next) }
        return chain
    }

    /// Se a seta de uma aponta para a outra e a ligação, no lugar das que as duas já têm, não fecha um círculo.
    public func canLink(_ from: Int, _ to: Int) -> Bool {
        guard next.indices.contains(from), next.indices.contains(to), board.targets(of: from).contains(to) else { return false }
        var cell: Int? = to
        while let current = cell {
            if current == from { return false }
            cell = next[current]
        }
        return true
    }
}

extension SignpostState: Codable {
    private enum CodingKeys: CodingKey { case board, next }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let state = SignpostState(
            board: try container.decode(SignpostBoard.self, forKey: .board),
            next: try container.decode([Int?].self, forKey: .next))
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .next, in: container, debugDescription: "As ligações não combinam com o tabuleiro.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board, forKey: .board)
        try container.encode(next, forKey: .next)
    }
}

// MARK: Jogada

public enum SignpostMove: Codable, Equatable, Sendable {
    /// Desfaz as ligações que ocupavam o lugar.
    case link(from: Int, to: Int)
    /// Tira a ligação que sai da casa.
    case cut(from: Int)
    /// Tira a ligação que chega e a que sai.
    case isolate(cell: Int)
}

// MARK: O que a interface mostra

public struct SignpostAnalysis: Equatable, Sendable {
    public enum Label: Equatable, Sendable {
        case number(Int)
        /// Um trecho que ainda não tem número: qual trecho e o lugar nele, a partir de 1.
        case step(chain: Int, place: Int)
        case blank
    }

    public let labels: [Label]
    /// Casas cujo número contraria outro.
    public let conflicts: Set<Int>
    public let linkCount: Int
    public let isSolved: Bool

    public init(of state: SignpostState) {
        let board = state.board
        var labels = Array(repeating: Label.blank, count: board.count), conflicts: Set<Int> = []
        var owners: [Int: [Int]] = [:], chains = 0, seen: Set<Int> = []
        for cell in 0..<board.count where !seen.contains(cell) {
            let chain = state.chain(of: cell)
            seen.formUnion(chain)
            // O primeiro número impresso do trecho manda; os outros precisam concordar com ele.
            if let anchor = chain.indices.first(where: { board.numbers[chain[$0]] != nil }) {
                let start = board.numbers[chain[anchor]]! - anchor
                for (place, cell) in chain.enumerated() {
                    let number = start + place
                    if let printed = board.numbers[cell], printed != number { conflicts.formUnion([cell, chain[anchor]]) }
                    if !(1...board.count).contains(number) { conflicts.insert(cell) }
                    labels[cell] = .number(board.numbers[cell] ?? number)
                    owners[board.numbers[cell] ?? number, default: []].append(cell)
                }
            } else if chain.count > 1 {
                for (place, cell) in chain.enumerated() { labels[cell] = .step(chain: chains, place: place + 1) }
                chains += 1
            }
        }
        for cells in owners.values where cells.count > 1 { conflicts.formUnion(cells) }
        self.labels = labels
        self.conflicts = conflicts
        linkCount = state.next.count { $0 != nil }
        isSolved = linkCount == board.count - 1 && conflicts.isEmpty
    }
}
