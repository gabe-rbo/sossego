import SuiteCore

public struct SnakeOptions: Codable, Hashable, Sendable {
    public enum Speed: String, CaseIterable, Codable, Sendable {
        case calm, normal, fast, frantic

        public var name: String {
            switch self {
            case .calm: "Calma"
            case .normal: "Normal"
            case .fast: "Rápida"
            case .frantic: "Alucinante"
            }
        }

        /// Passos da simulação entre duas casas.
        public var interval: Int {
            switch self {
            case .calm: 11
            case .normal: 8
            case .fast: 6
            case .frantic: 4
            }
        }
    }

    public enum Field: String, CaseIterable, Codable, Sendable {
        case small, medium, large

        public var name: String {
            switch self {
            case .small: "Pequeno"
            case .medium: "Médio"
            case .large: "Grande"
            }
        }

        public var size: GridSize {
            switch self {
            case .small: GridSize(rows: 11, columns: 15)
            case .medium: GridSize(rows: 15, columns: 21)
            case .large: GridSize(rows: 21, columns: 29)
            }
        }
    }

    public var speed: Speed
    public var field: Field
    /// Sem paredes, quem sai por um lado volta pelo outro.
    public var wraps: Bool
    /// A cada cinco frutas a cobra anda um pouco mais depressa.
    public var accelerates: Bool

    public init(speed: Speed = .normal, field: Field = .medium, wraps: Bool = false, accelerates: Bool = true) {
        self.speed = speed
        self.field = field
        self.wraps = wraps
        self.accelerates = accelerates
    }

    /// Chave do recorde: cada combinação tem o seu.
    public var recordMode: String { "\(speed.rawValue)-\(field.rawValue)-\(wraps)-\(accelerates)" }
}

public struct SnakeState: Codable, Equatable, Sendable {
    public struct Bonus: Codable, Equatable, Sendable {
        public var point: GridPoint
        public var ticksLeft: Int

        public init(point: GridPoint, ticksLeft: Int) {
            self.point = point
            self.ticksLeft = ticksLeft
        }
    }

    public enum End: String, Codable, Sendable { case crashed, filled }

    public var size: GridSize
    public var wraps: Bool
    public var accelerates: Bool
    /// Da cabeça à cauda.
    public var body: [GridPoint]
    public var heading: GridDirection
    /// Curvas pedidas e ainda não feitas, na ordem.
    public var queued: [GridDirection] = []
    public var food: GridPoint?
    public var bonus: Bonus?
    /// Casas que a cobra ainda vai crescer.
    public var growth = 0
    public var score = 0
    public var eaten = 0
    public var interval: Int
    public var sinceStep = 0
    /// A cobra só anda depois do primeiro comando.
    public var isWaiting = true
    /// Há quantos passos ela espera, para a tela pausar quem saiu de perto.
    public var waited = 0
    /// Onde estava a cauda antes do último movimento, para o desenho deslizar.
    public var previousTail: GridPoint?
    public var end: End?
    public var random: SeededGenerator

    public var head: GridPoint { body[0] }

    /// A direção em que a cobra vai estar depois das curvas já pedidas.
    public var plannedHeading: GridDirection { queued.last ?? heading }

    /// A curva que leva a cabeça em direção a uma casa clicada: sempre de lado em relação ao rumo atual.
    public func turn(toward target: GridPoint) -> GridDirection? {
        switch plannedHeading {
        case .left, .right:
            target.row < head.row ? .up : target.row > head.row ? .down : nil
        case .up, .down:
            target.column < head.column ? .left : target.column > head.column ? .right : nil
        }
    }
}

public enum SnakeRules: RealtimeRules {
    public typealias Options = SnakeOptions
    public typealias State = SnakeState

    public enum Input: Codable, Equatable, Sendable {
        case turn(GridDirection)
    }

    public static let rulesVersion = 2
    public static let defaultOptions = SnakeOptions()

    static let bonusTicks = 480
    static let bonusValue = 5
    static let queueLimit = 3

    public static func newGame(options: SnakeOptions, seed: UInt64) -> SnakeState {
        let size = options.field.size
        let row = size.rows / 2
        let head = size.columns / 3
        var state = SnakeState(
            size: size, wraps: options.wraps, accelerates: options.accelerates,
            body: (0..<3).map { GridPoint(row, head - $0) }, heading: .right,
            interval: options.speed.interval, random: SeededGenerator(seed: seed))
        state.food = freeCell(&state)
        return state
    }

    public static func apply(_ input: Input, to state: inout SnakeState) -> Bool {
        guard case .turn(let direction) = input, state.end == nil else { return false }
        let planned = state.plannedHeading
        guard direction != planned.opposite else { return false }
        if direction == planned {
            // Enquanto espera, a própria direção dá a largada.
            guard state.isWaiting else { return false }
        } else {
            guard state.queued.count < queueLimit else { return false }
            state.queued.append(direction)
        }
        if state.isWaiting {
            state.isWaiting = false
            state.sinceStep = state.interval - 1
        }
        return true
    }

    public static func tick(_ state: inout SnakeState) {
        guard state.end == nil else { return }
        if state.isWaiting {
            state.waited += 1
            return
        }
        if state.bonus != nil {
            state.bonus!.ticksLeft -= 1
            if state.bonus!.ticksLeft <= 0 { state.bonus = nil }
        }
        state.sinceStep += 1
        if state.sinceStep >= state.interval {
            state.sinceStep = 0
            move(&state)
        }
    }

    public static func status(of state: SnakeState) -> GameStatus {
        switch state.end {
        case .crashed: .finished(.lost)
        case .filled: .finished(.solved)
        case nil: .playing
        }
    }

    private static func move(_ state: inout SnakeState) {
        if !state.queued.isEmpty { state.heading = state.queued.removeFirst() }
        var next = state.head.moved(state.heading)
        if state.wraps {
            next.row = (next.row + state.size.rows) % state.size.rows
            next.column = (next.column + state.size.columns) % state.size.columns
        } else if !state.size.contains(next) {
            state.end = .crashed
            return
        }
        // A casa da cauda fica livre no mesmo movimento, a menos que a cobra esteja crescendo.
        let solid = state.growth > 0 ? state.body.count : state.body.count - 1
        if state.body[0..<solid].contains(next) {
            state.end = .crashed
            return
        }
        if state.growth > 0 {
            state.growth -= 1
            state.previousTail = nil
        } else {
            state.previousTail = state.body.removeLast()
        }
        state.body.insert(next, at: 0)
        // Se não havia casa livre para a fruta, tenta de novo agora.
        if state.food == nil, state.eaten > 0 { state.food = freeCell(&state) }

        if next == state.food {
            eat(&state)
        } else if next == state.bonus?.point {
            state.score += bonusValue
            state.growth += 2
            state.bonus = nil
        }
        if state.body.count == state.size.count { state.end = .filled }
    }

    private static func eat(_ state: inout SnakeState) {
        state.score += 1
        state.eaten += 1
        state.growth += 1
        state.food = freeCell(&state)
        if state.accelerates, state.eaten % 5 == 0 { state.interval = max(3, state.interval - 1) }
        if state.eaten % 6 == 0, state.bonus == nil, let point = freeCell(&state) {
            state.bonus = .init(point: point, ticksLeft: bonusTicks)
        }
    }

    /// Uma casa sem cobra, fruta nem prêmio, sorteada com o gerador da partida.
    private static func freeCell(_ state: inout SnakeState) -> GridPoint? {
        var taken = Array(repeating: false, count: state.size.count)
        for point in state.body { taken[state.size.index(point)] = true }
        if let food = state.food { taken[state.size.index(food)] = true }
        if let bonus = state.bonus { taken[state.size.index(bonus.point)] = true }
        let free = taken.indices.filter { !taken[$0] }
        return state.random.element(of: free).map(state.size.point)
    }
}
