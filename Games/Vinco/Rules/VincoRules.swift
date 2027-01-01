import SuiteCore

/// Vinco: dobre uma folha até ela ficar no formato do tracejado, ou caber dentro dele.
public enum VincoRules: GameRules {
    public typealias Options = VincoOptions
    public typealias State = VincoState
    public typealias Move = VincoMove

    public static let rulesVersion = 1
    public static let defaultOptions = VincoOptions()

    public static func newGame(options: VincoOptions, seed: UInt64) throws -> VincoState {
        try VincoGenerator.start(options: options, seed: seed)
    }

    public static func applying(_ move: VincoMove, to state: VincoState) -> VincoState? {
        guard !status(of: state).isFinished else { return nil }
        return switch move {
        case .fold(let fold): state.folding(fold)
        case .back(let count): state.goingBack(count)
        }
    }

    public static func status(of state: VincoState) -> GameStatus {
        if state.isDone { return .finished(.solved) }
        return state.foldsLeft == 0 ? .finished(.lost) : .playing
    }
}

// MARK: Opções

public enum VincoGoal: Int, CaseIterable, Codable, Sendable {
    /// O papel fica igual ao tracejado.
    case shape
    /// Nenhum pedaço do papel fica fora do tracejado. Pode sobrar espaço.
    case fit

    public var title: String {
        switch self {
        case .shape: "Ficar no formato"
        case .fit: "Caber dentro"
        }
    }
}

public enum VincoLevel: Int, CaseIterable, Codable, Sendable {
    /// Folha de poucas casas, e toda dobra segue um lado do tracejado.
    case easy
    /// Folha maior. Ainda há um caminho só com dobras que seguem o tracejado.
    case medium
    /// Com o mínimo de dobras, alguma delas precisa cair onde o tracejado não mostra.
    case hard

    public var title: String {
        switch self {
        case .easy: "Fácil"
        case .medium: "Médio"
        case .hard: "Difícil"
        }
    }
}

/// Quantas dobras há além do mínimo.
public enum VincoSpare: Int, CaseIterable, Codable, Sendable {
    case none, one, two, unlimited

    public var title: String {
        switch self {
        case .none: "Nenhuma"
        case .one: "1 dobra"
        case .two: "2 dobras"
        case .unlimited: "Sem limite"
        }
    }
}

public struct VincoOptions: Codable, Hashable, Sendable {
    public static let foldCounts = 2...5

    public var goal: VincoGoal
    /// O mínimo de dobras do desenho.
    public var folds: Int
    public var level: VincoLevel
    public var spare: VincoSpare

    public init(goal: VincoGoal = .shape, folds: Int = 3, level: VincoLevel = .easy, spare: VincoSpare = .one) {
        self.goal = goal
        self.folds = folds
        self.level = level
        self.spare = spare
    }
}

// MARK: Posição

public struct VincoState: Equatable, Sendable {
    /// Casas de cada lado da folha: 4 ou 6. A mesa tem uma casa a mais em volta.
    public let side: Int
    public let goal: VincoGoal
    public let target: Silhouette
    /// Provado: com menos dobras não dá.
    public let minimum: Int
    /// `nil` quando não há limite.
    public let limit: Int?
    /// As dobras que fizeram o tracejado. A vitória e a dica nunca olham para elas.
    let drawing: [Fold]
    public private(set) var trail: [Fold] = []
    public private(set) var paper: Silhouette
    public private(set) var stack: PaperStack

    /// O tracejado é a mancha de uma folha dobrada assim. Falha se uma das dobras não pode ser feita. Quem chama garante
    /// que não dá com menos.
    init?(side: Int, goal: VincoGoal, drawing: [Fold], limit: Int?) {
        guard [4, 6].contains(side), !drawing.isEmpty, limit.map({ $0 >= drawing.count }) ?? true else { return nil }
        let sheet = Self.sheet(side), table = Self.table(side)
        var target = sheet
        for fold in drawing {
            guard let next = fold.ready?(target, table: table) else { return nil }
            target = next
        }
        self.side = side
        self.goal = goal
        self.target = target
        self.limit = limit
        self.drawing = drawing
        minimum = drawing.count
        paper = sheet
        stack = PaperStack(square: side, at: Self.origin(side))
    }

    static func origin(_ side: Int) -> Int { (8 - side) / 2 }
    static func sheet(_ side: Int) -> Silhouette { Silhouette(square: side, at: origin(side)) }
    static func table(_ side: Int) -> Silhouette { Silhouette(square: side + 2, at: origin(side) - 1) }

    /// Onde a mesa começa e termina, em casas, nas duas direções.
    public var tableRange: ClosedRange<Int> { Self.origin(side) - 1...Self.origin(side) + side + 1 }
    var table: Silhouette { Self.table(side) }

    public var foldsLeft: Int? { limit.map { $0 - trail.count } }
    public var isDone: Bool { VincoSolver(target: target, table: table, goal: goal, folds: []).isDone(paper) }

    /// Por que uma dobra não pode ser feita.
    public enum Refusal: Sendable {
        /// A reta não passa pelo papel.
        case missesPaper
        case leavesTable
    }

    public func refusal(of fold: Fold) -> Refusal? {
        guard let ready = fold.ready else { return .missesPaper }
        let moved = paper & ready.moving
        if moved.isEmpty || moved == paper { return .missesPaper }
        return ready(paper, table: table) == nil ? .leavesTable : nil
    }

    /// Onde cai o pedaço que a dobra leva, ou `nil` se ela não pode ser feita.
    public func landing(of fold: Fold) -> Silhouette? {
        guard let ready = fold.ready, ready(paper, table: table) != nil else { return nil }
        return (paper & ready.moving).reflected(in: fold.crease)
    }

    /// As retas de uma direção que cortam o papel, em ordem.
    public func offsets(of axis: Crease.Axis) -> [Int] {
        Crease.all.filter { $0.axis == axis && refusal(of: Fold($0, movesLow: true)) != .missesPaper }.map(\.offset).sorted()
    }

    fileprivate func folding(_ fold: Fold) -> VincoState? {
        guard foldsLeft != 0, let next = fold.ready?(paper, table: table) else { return nil }
        var state = self
        state.paper = next
        state.stack = stack.folded(by: fold)
        state.trail.append(fold)
        return state
    }

    fileprivate func goingBack(_ count: Int) -> VincoState? {
        guard count > 0, count <= trail.count else { return nil }
        return position(after: trail.count - count)
    }

    /// A posição depois das primeiras dobras desta partida.
    func position(after count: Int) -> VincoState {
        var state = self
        (state.trail, state.paper, state.stack) = ([], Self.sheet(side), PaperStack(square: side, at: Self.origin(side)))
        for fold in trail.prefix(count) { state = state.folding(fold)! }
        return state
    }
}

/// Salva o desenho e as dobras feitas. Ao abrir, a partida é refeita, e uma dobra impossível recusa o arquivo.
extension VincoState: Codable {
    private enum CodingKeys: CodingKey { case side, goal, drawing, limit, trail }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func broken(_ key: CodingKeys) -> DecodingError {
            .dataCorruptedError(forKey: key, in: container, debugDescription: "Partida de Vinco inválida.")
        }
        guard var state = VincoState(
            side: try container.decode(Int.self, forKey: .side), goal: try container.decode(VincoGoal.self, forKey: .goal),
            drawing: try container.decode([Fold].self, forKey: .drawing), limit: try container.decodeIfPresent(Int.self, forKey: .limit))
        else { throw broken(.drawing) }
        for fold in try container.decode([Fold].self, forKey: .trail) {
            guard let next = state.folding(fold) else { throw broken(.trail) }
            state = next
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(side, forKey: .side)
        try container.encode(goal, forKey: .goal)
        try container.encode(drawing, forKey: .drawing)
        try container.encodeIfPresent(limit, forKey: .limit)
        try container.encode(trail, forKey: .trail)
    }
}

// MARK: Jogada

public enum VincoMove: Codable, Equatable, Sendable {
    case fold(Fold)
    /// Abre tantas dobras de uma vez. É o que a dica oferece quando não conhece saída dali.
    case back(Int)
}

extension Fold {
    /// A dobra que leva um ponto do papel até onde o ponteiro está, na reta mais próxima. Em casas da mesa.
    /// `nil` se o ponteiro mal se mexeu.
    public static func carrying(fromX: Double, fromY: Double, toX: Double, toY: Double) -> Fold? {
        let (dx, dy) = (toX - fromX, toY - fromY)
        guard dx * dx + dy * dy >= 0.16 else { return nil }
        // Das oito direções, a mais parecida com a do gesto. A tangente de 22,5° separa as retas das diagonais.
        let axis: Crease.Axis = abs(dy) <= abs(dx) * 0.41421356 ? .vertical
            : abs(dx) <= abs(dy) * 0.41421356 ? .horizontal : (dx > 0) == (dy > 0) ? .rising : .falling
        let probe = Crease(axis, 0)
        let (start, end) = (probe.measure(fromX, fromY), probe.measure(toX, toY))
        return Fold(Crease(axis, Int(((start + end) / 2).rounded())), movesLow: start < end)
    }
}
