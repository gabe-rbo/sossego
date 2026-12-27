import SuiteCore

public struct BatalhaNavalOptions: Codable, Hashable, Sendable {
    public enum Fleet: String, CaseIterable, Codable, Sendable {
        case five, ten, small

        public var name: String {
            switch self {
            case .five: "Cinco navios"
            case .ten: "Dez navios"
            case .small: "Dez navios pequenos"
            }
        }

        /// O tamanho de cada navio, do maior para o menor.
        public var lengths: [Int] {
            switch self {
            case .five: [5, 4, 3, 3, 2]
            case .ten: [5, 4, 4, 3, 3, 3, 2, 2, 2, 2]
            case .small: [4, 3, 3, 2, 2, 2, 1, 1, 1, 1]
            }
        }
    }

    public enum Shots: String, CaseIterable, Codable, Sendable {
        case one, untilMiss, three, perShip

        public var name: String {
            switch self {
            case .one: "Um por vez"
            case .untilMiss: "Acertou, atira de novo"
            case .three: "Três por vez"
            case .perShip: "Um por navio que restar"
            }
        }
    }

    // O nível não é regra: as variantes prontas o preservam.
    public var level: ComputerLevel

    public var fleet: Fleet
    public var shots: Shots
    /// Navios podem ficar encostados.
    public var allowsTouching: Bool
    /// Quem perde um navio avisa qual foi. Sem isto, só se sabe que o tiro acertou.
    public var announcesSunk: Bool

    public init(
        level: ComputerLevel = .casual, fleet: Fleet = .five, shots: Shots = .one, allowsTouching: Bool = false,
        announcesSunk: Bool = true
    ) {
        self.level = level
        self.fleet = fleet
        self.shots = shots
        self.allowsTouching = allowsTouching
        self.announcesSunk = announcesSunk
    }

    static let touching = Harbor(side: BatalhaNavalRules.side, allowsTouching: true)
    static let apart = Harbor(side: BatalhaNavalRules.side, allowsTouching: false)
    var harbor: Harbor { allowsTouching ? Self.touching : Self.apart }
}

public enum BatalhaNavalRules: MultiplayerRules {
    public typealias Options = BatalhaNavalOptions
    public typealias State = BatalhaNavalState
    public typealias Observation = BatalhaNavalObservation

    public enum Move: Codable, Hashable, Sendable {
        /// Antes da batalha: põe um navio da pessoa em outro lugar.
        case place(Int, Ship)
        /// Antes da batalha: sorteia a frota da pessoa.
        case shuffle
        case start
        case fire(GridPoint)
        /// Em uma sala, o mesmo para a frota do segundo lugar.
        case placeOther(Int, Ship)
        case shuffleOther
    }

    public static let side = 10
    public static let size = GridSize(rows: side, columns: side)
    public static let rulesVersion = 1
    public static let defaultOptions = BatalhaNavalOptions()
    /// O lugar da pessoa e o do computador.
    public static let person = Seat(0), computer = Seat(1)

    public static func newGame(options: Options, seed: UInt64) throws -> BatalhaNavalState {
        BatalhaNavalState(options: options, random: SeededGenerator(seed: seed))
    }

    public static func applying(_ move: Move, to state: BatalhaNavalState) -> BatalhaNavalState? { state.applying(move) }

    public static func status(of state: BatalhaNavalState) -> GameStatus {
        state.winner.map { .finished(.won(by: [$0])) } ?? .playing
    }

    /// Todo tiro mostra algo que estava escondido: o que há na casa, ou onde o adversário mirou.
    public static func reveals(_ move: Move, from old: BatalhaNavalState, to new: BatalhaNavalState) -> Bool {
        if case .fire = move { true } else { false }
    }

    public static func seatToMove(in state: BatalhaNavalState) -> Seat? {
        guard state.winner == nil else { return nil }
        return state.isPlacing ? person : state.turn
    }

    public static func observation(of state: BatalhaNavalState, for seat: Seat) -> BatalhaNavalObservation {
        BatalhaNavalObservation(options: state.options, marks: state.marks(on: 1 - seat.index),
                                afloat: state.knownAfloat(on: 1 - seat.index))
    }
}

/// O que se sabe de uma casa do mar adversário.
public enum SeaMark: Codable, Hashable, Sendable {
    case unknown
    case miss
    case hit
    /// Faz parte de um navio que já afundou.
    case sunk
}

/// O mar adversário como quem atira o vê. A posição dos navios não está aqui.
public struct BatalhaNavalObservation: Hashable, Sendable {
    public let options: BatalhaNavalOptions
    /// Por linhas.
    public let marks: [SeaMark]
    /// Tamanhos dos navios que ainda não se sabe que afundaram.
    public let afloat: [Int]
}

public struct BatalhaNavalState: Codable, Equatable, Sendable {
    /// Um lado do mar: a frota e os tiros que recebeu.
    public struct Sea: Codable, Equatable, Sendable {
        public internal(set) var ships: [Ship]
        /// Na ordem em que caíram.
        public internal(set) var shots: [GridPoint] = []

        /// Em uma sala, o que o outro Mac recebe no lugar dos navios que ainda não foram achados.
        var veil: Veil?

        struct Veil: Codable, Equatable, Sendable {
            var marks: [SeaMark]
            /// Tamanhos dos navios que não se sabe que afundaram.
            var lengths: [Int]
        }

        public func isSunk(_ ship: Ship) -> Bool { ship.points.allSatisfy(shots.contains) }
        public func ship(at point: GridPoint) -> Ship? { ships.first { $0.points.contains(point) } }
        public var afloat: Int { veil?.lengths.count ?? ships.count { !isSunk($0) } }
        public var hits: Int { shots.count { ship(at: $0) != nil } }
    }

    public let options: BatalhaNavalOptions
    /// O mar da pessoa e o do computador. A interface não pode mostrar os navios do segundo antes do fim.
    public internal(set) var seas: [Sea]
    public private(set) var isPlacing = true
    public internal(set) var turn = BatalhaNavalRules.person
    /// Tiros que faltam nesta vez.
    public private(set) var shotsLeft = 1
    var random: SeededGenerator

    init(options: BatalhaNavalOptions, random: SeededGenerator) {
        self.options = options
        self.random = random
        // Cada frota vem de um sorteio próprio: sortear a sua de novo não muda a do computador.
        var hidden = SeededGenerator(seed: self.random.next())
        seas = [
            Sea(ships: options.harbor.randomFleet(options.fleet.lengths, &self.random)),
            Sea(ships: options.harbor.randomFleet(options.fleet.lengths, &hidden)),
        ]
    }

    /// Uma batalha montada, para testes.
    init(options: BatalhaNavalOptions, person: [Ship], computer: [Ship]) {
        self.init(options: options, random: SeededGenerator(seed: 1))
        seas = [Sea(ships: person), Sea(ships: computer)]
        begin(BatalhaNavalRules.person)
    }

    public var winner: Seat? {
        if seas[1].afloat == 0 { return BatalhaNavalRules.person }
        return seas[0].afloat == 0 ? BatalhaNavalRules.computer : nil
    }

    /// O que quem atira neste mar vê.
    public func marks(on side: Int) -> [SeaMark] {
        let sea = seas[side]
        if let veil = sea.veil { return veil.marks }
        var marks = Array(repeating: SeaMark.unknown, count: BatalhaNavalRules.size.count)
        for shot in sea.shots {
            let ship = sea.ship(at: shot)
            marks[shot.row * BatalhaNavalRules.side + shot.column] =
                ship == nil ? .miss : options.announcesSunk && sea.isSunk(ship!) ? .sunk : .hit
        }
        return marks
    }

    /// Tamanhos dos navios que quem atira neste mar ainda procura.
    public func knownAfloat(on side: Int) -> [Int] {
        if let veil = seas[side].veil { return veil.lengths }
        return seas[side].ships.filter { !options.announcesSunk || !seas[side].isSunk($0) }.map(\.length)
    }

    /// Se o navio `index` da pessoa pode ficar neste lugar, com os outros onde estão.
    public func canPlace(_ index: Int, _ ship: Ship) -> Bool {
        canPlace(index, ship, on: 0)
    }

    private func canPlace(_ index: Int, _ ship: Ship, on side: Int) -> Bool {
        guard isPlacing, seas[side].ships.indices.contains(index), seas[side].ships[index].length == ship.length,
              seas[side].veil == nil else { return false }
        var ships = seas[side].ships
        ships[index] = ship
        return options.harbor.isValid(ships)
    }

    public func canFire(at point: GridPoint) -> Bool {
        !isPlacing && winner == nil && BatalhaNavalRules.size.contains(point)
            && !seas[1 - turn.index].shots.contains(point)
    }

    func applying(_ move: BatalhaNavalRules.Move) -> BatalhaNavalState? {
        var next = self
        switch move {
        case .place(let index, let ship):
            guard canPlace(index, ship), seas[0].ships[index] != ship else { return nil }
            next.seas[0].ships[index] = ship
        case .placeOther(let index, let ship):
            guard canPlace(index, ship, on: 1), seas[1].ships[index] != ship else { return nil }
            next.seas[1].ships[index] = ship
        case .shuffleOther:
            guard isPlacing, seas[1].veil == nil else { return nil }
            next.seas[1].ships = options.harbor.randomFleet(options.fleet.lengths, &next.random)
        case .shuffle:
            guard isPlacing else { return nil }
            next.seas[0].ships = options.harbor.randomFleet(options.fleet.lengths, &next.random)
        case .start:
            guard isPlacing else { return nil }
            next.begin(BatalhaNavalRules.person)
        case .fire(let point):
            guard canFire(at: point) else { return nil }
            let target = 1 - turn.index
            next.seas[target].shots.append(point)
            guard next.winner == nil else { return next }
            if options.shots != .untilMiss || seas[target].ship(at: point) == nil { next.shotsLeft -= 1 }
            if next.shotsLeft == 0 { next.begin(Seat(target)) }
        }
        return next
    }

    private mutating func begin(_ seat: Seat) {
        isPlacing = false
        turn = seat
        let free = BatalhaNavalRules.size.count - seas[1 - seat.index].shots.count
        switch options.shots {
        case .one, .untilMiss: shotsLeft = 1
        case .three: shotsLeft = min(3, free)
        case .perShip: shotsLeft = min(seas[seat.index].afloat, free)
        }
    }
}
