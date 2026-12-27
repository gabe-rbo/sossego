import SuiteCore

/// Escolhas antes de começar um vitral.
public struct StainedGlassOptions: Codable, Hashable, Sendable {
    public enum Mode: String, CaseIterable, Codable, Sendable {
        case thirtyMoves, calm

        public var name: String {
            switch self {
            case .thirtyMoves: "30 jogadas"
            case .calm: "Sem pressa"
            }
        }
    }

    public static let colorCounts = [5, 6, 7]

    public var mode: Mode
    /// Quantas cores de vidro: quanto mais, mais difícil formar trios.
    public var colors: Int

    public init(mode: Mode = .thirtyMoves, colors: Int = 6) {
        self.mode = mode
        self.colors = colors
    }

    /// Chave do recorde: cada combinação tem o seu.
    public var recordMode: String { "\(mode.rawValue)-\(colors)" }
}

/// Um caco de vidro. Os especiais nascem de fileiras maiores que três.
public struct Pane: Codable, Hashable, Sendable {
    public enum Special: String, Codable, Sendable {
        case plain
        /// Quatro em linha: ao sair, leva a fileira ou a coluna inteira.
        case row, column
        /// Duas fileiras que se cruzam: ao sair, leva os vizinhos em volta.
        case burst
        /// Cinco em linha: trocada com um caco, leva todos os daquela cor.
        case rose
    }

    /// Acompanha o caco enquanto ele cai, para a animação.
    public let id: Int
    public internal(set) var color: Int
    public internal(set) var special: Special

    public init(id: Int, color: Int, special: Special = .plain) {
        self.id = id
        self.color = color
        self.special = special
    }
}

/// Trocar dois cacos vizinhos.
public struct PaneSwap: Codable, Equatable, Sendable {
    public var from: Int
    public var to: Int

    public init(_ from: Int, _ to: Int) {
        self.from = from
        self.to = to
    }
}

public struct StainedGlassState: Codable, Equatable, Sendable {
    public static let size = GridSize(rows: 7, columns: 9)

    public var colors: Int
    public var mode: StainedGlassOptions.Mode
    /// Linha a linha. Em repouso não há casa vazia.
    public internal(set) var panes: [Pane]
    public internal(set) var score = 0
    /// `nil` no modo sem pressa.
    public internal(set) var movesLeft: Int?
    /// A maior cascata de uma jogada só.
    public internal(set) var bestCascade = 0
    /// A última troca, para a tela refazer o caminho.
    public internal(set) var lastSwap: PaneSwap?
    var nextID: Int
    var random: SeededGenerator

    /// Uma posição escrita à mão, uma cor por casa. Recusa tamanhos e cores errados.
    public init?(colors: [Int], palette: Int = 6, specials: [Int: Pane.Special] = [:], movesLeft: Int? = 30,
                 seed: UInt64 = 0) {
        guard colors.count == Self.size.count, colors.allSatisfy({ (0..<palette).contains($0) }) else { return nil }
        self.colors = palette
        mode = movesLeft == nil ? .calm : .thirtyMoves
        panes = colors.enumerated().map { index, color in
            let special = specials[index] ?? .plain
            return Pane(id: index, color: special == .rose ? -1 : color, special: special)
        }
        self.movesLeft = movesLeft
        nextID = colors.count
        random = SeededGenerator(seed: seed)
    }

    init(colors: Int, mode: StainedGlassOptions.Mode, random: SeededGenerator) {
        self.colors = colors
        self.mode = mode
        panes = []
        movesLeft = mode == .thirtyMoves ? 30 : nil
        nextID = 0
        self.random = random
    }
}
