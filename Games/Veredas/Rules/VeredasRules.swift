import SuiteCore

/// Onde pôr a peça da vez e, se quiser, em que trecho dela pôr uma bandeirinha ou o beija-flor. Em vez disso, dá para
/// chamar de volta o beija-flor que já estava pousado.
public struct VeredasMove: Codable, Equatable, Hashable, Sendable {
    public enum Flight: String, Codable, Sendable {
        /// Pousa em `claim`, no lugar de uma bandeirinha.
        case lands
        /// Volta para a mão e pontua na hora. `claim` fica vazio.
        case returns
    }

    public var point: GridPoint
    public var rotation: Int
    /// Posição em `Tile.segments`.
    public var claim: Int?
    public var flight: Flight?

    public init(_ point: GridPoint, rotation: Int, claim: Int? = nil, flight: Flight? = nil) {
        self.point = point
        self.rotation = rotation
        self.claim = claim
        self.flight = flight
    }
}

/// Uma região que acabou de pontuar.
public struct VeredasScore: Codable, Equatable, Sendable {
    public let landmark: Landmark
    public let points: Int
    public let winners: [Int]
    /// Um trecho da região, para achá-la na mesa.
    public let segment: Int
}

/// A parte da partida que todos veem e que muda a cada jogada.
public struct VeredasTable: Equatable, Sendable {
    public let options: VeredasOptions
    public private(set) var land: Landscape
    public private(set) var scores: [Int]
    /// Bandeirinhas na mão de cada um.
    public private(set) var flags: [Int]
    /// O trecho em que está o beija-flor de cada um, ou -1 na mão. Vazio se a partida não tem beija-flor.
    private(set) var perches: [Int]
    /// Pontos por jogador e tipo de região, jogador por jogador.
    private(set) var tally: [Int]
    /// O que pontuou na última jogada.
    public private(set) var events: [VeredasScore] = []

    init(options: VeredasOptions) {
        self.options = options
        land = Landscape()
        land.place(options.hasRiver ? Tile.spring : Tile.start, at: GridPoint(0, 0), rotation: 0)
        scores = Array(repeating: 0, count: options.players)
        flags = Array(repeating: options.flags, count: options.players)
        perches = options.hasHummingbird ? Array(repeating: -1, count: options.players) : []
        tally = Array(repeating: 0, count: options.players * Landmark.allCases.count)
    }

    public func points(of player: Int, from landmark: Landmark) -> Int {
        tally[player * Landmark.allCases.count + landmark.rawValue]
    }

    public func hasBirdInHand(_ player: Int) -> Bool { !perches.isEmpty && perches[player] < 0 }

    /// A peça e o trecho dela em que está o beija-flor de alguém, ou `nil` se está na mão.
    public func perch(of player: Int) -> (tile: Int, segment: Int)? {
        guard !perches.isEmpty, perches[player] >= 0 else { return nil }
        let tile = land.tile(of: perches[player])
        return (tile, perches[player] - land.segmentID(tile: tile, 0))
    }

    /// Quanto vale chamar o beija-flor depois de pôr a peça em `point`.
    public func birdPoints(of player: Int, placingAt point: GridPoint) -> Int? {
        perch(of: player).map { perch in
            let home = land.tiles[perch.tile].point
            let isNear = abs(home.row - point.row) <= 1 && abs(home.column - point.column) <= 1
            return land.surroundings(of: perch.tile) + (isNear ? 1 : 0)
        }
    }

    /// Aplica a jogada inteira: peça, bandeirinha ou beija-flor e pontos do que se fechou.
    mutating func play(_ kind: Int, _ move: VeredasMove, by player: Int) -> Bool {
        guard (0..<4).contains(move.rotation), abs(move.point.row) < 200, abs(move.point.column) < 200,
              land.index(at: move.point) == nil else { return false }
        guard land.accepts(kind, move.rotation, at: move.point, demand: land.demand(at: move.point)) else { return false }
        if !events.isEmpty { events = [] }
        let tile = land.place(kind, at: move.point, rotation: move.rotation)
        if let claim = move.claim {
            guard Tile.all[kind].segments.indices.contains(claim) else { return false }
            let landmark = Tile.all[kind].segments[claim].landmark, segment = land.segmentID(tile: tile, claim)
            guard land.regions[land.root(segment)].flags == 0 else { return false }
            switch move.flight {
            case .lands:
                guard landmark.isNook, hasBirdInHand(player) else { return false }
                perches[player] = segment
            case .returns: return false
            case nil:
                guard flags[player] > 0, landmark != .garden, options.scoresMeadows || landmark != .meadow
                else { return false }
                flags[player] -= 1
            }
            land.claim(segment, by: player)
        } else if let flight = move.flight {
            guard flight == .returns, let perch = perch(of: player) else { return false }
            award(perches[player], tile: perch.tile, isOver: false)
        }
        settle(around: tile)
        return true
    }

    private mutating func settle(around tile: Int) {
        let placed = land.tiles[tile]
        for (local, segment) in placed.tile.segments.enumerated()
        where segment.landmark == .forest || segment.landmark == .trail {
            let root = land.root(land.segmentID(tile: tile, local))
            // Uma região que passa duas vezes pela peça já ficou sem bandeirinhas na primeira.
            if land.regions[root].open == 0 { award(root, tile: tile, isOver: false) }
        }
        for row in -1...1 {
            for column in -1...1 {
                guard let index = land.index(at: GridPoint(placed.point.row + row, placed.point.column + column)),
                      let local = land.tiles[index].tile.nook
                else { continue }
                let segment = land.segmentID(tile: index, local)
                if land.regions[segment].flags != 0, land.surroundings(of: index) == 9 {
                    award(segment, tile: index, isOver: false)
                }
            }
        }
    }

    /// Quanto uma região vale agora para quem a tiver.
    func worth(of root: Int, tile: Int) -> Int {
        let region = land.regions[root]
        switch region.landmark {
        case .trail:
            return region.open == 0 || options.scoresUnfinished ? region.size : 0
        case .forest:
            if region.open == 0 {
                let each = options.halvesSmallForests && region.size == 2 ? 1 : 2
                return each * (region.size + region.ipes)
            }
            return options.scoresUnfinished ? region.size + region.ipes : 0
        case .lookout, .garden:
            return land.surroundings(of: tile)
        case .meadow:
            return 0
        }
    }

    private mutating func award(_ root: Int, tile: Int, isOver: Bool, points: Int? = nil) {
        let region = land.regions[root]
        guard region.flags != 0 else { return }
        let points = points ?? worth(of: root, tile: tile)
        let winners = scores.indices.filter { region.winners & (1 << $0) != 0 }
        for winner in winners {
            scores[winner] += points
            tally[winner * Landmark.allCases.count + region.landmark.rawValue] += points
        }
        if points > 0 {
            events.append(VeredasScore(landmark: region.landmark, points: points, winners: winners, segment: root))
        }
        guard !isOver else { return }
        let returned = land.clearFlags(of: root)
        // Em um mirante ou jardim cabe uma só, e pode ser o beija-flor.
        if let player = perches.firstIndex(of: root) {
            perches[player] = -1
            return
        }
        for player in flags.indices { flags[player] += Int(returned >> UInt64(player * 8) & 0xFF) }
    }

    /// Conta o que ficou aberto e os campos. As bandeirinhas ficam na mesa, para dar para conferir.
    mutating func finish() {
        // O que a última peça fechou continua na lista.
        var meadows: [Int: Int] = [:]
        if options.scoresMeadows {
            for pair in land.meadowBorders(where: { $0.open == 0 }) { meadows[pair >> 16, default: 0] += 3 }
        }
        var seen: Set<Int> = []
        for (tile, placed) in land.tiles.enumerated() {
            for local in placed.tile.segments.indices {
                let root = land.root(land.segmentID(tile: tile, local))
                guard land.regions[root].flags != 0, seen.insert(root).inserted else { continue }
                award(root, tile: tile, isOver: true,
                      points: land.regions[root].landmark == .meadow ? meadows[root, default: 0] : nil)
            }
        }
    }
}

/// Sem beija-flor na partida, a mesa é escrita como na versão 0.1.0: sem os pousos e sem a conta dos jardins.
extension VeredasTable: Codable {
    private enum CodingKeys: String, CodingKey {
        case options, land, scores, flags, perches, tally, events
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        func check(_ condition: Bool) throws {
            guard condition else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Mesa impossível."))
            }
        }
        let options = try box.decode(VeredasOptions.self, forKey: .options)
        try check(options.isValid)
        self.init(options: options)
        land = try box.decode(Landscape.self, forKey: .land)
        scores = try box.decode([Int].self, forKey: .scores)
        flags = try box.decode([Int].self, forKey: .flags)
        let perches = try box.decodeIfPresent([Int].self, forKey: .perches) ?? []
        let written = try box.decode([Int].self, forKey: .tally)
        let all = Landmark.allCases.count, width = written.count / options.players
        try check(scores.count == options.players && flags.count == options.players && perches.count == self.perches.count
            && written.count == width * options.players && (width == all || width == all - 1 && perches.isEmpty))
        self.perches = perches
        for (index, points) in written.enumerated() { tally[index / width * all + index % width] = points }
        events = try box.decode([VeredasScore].self, forKey: .events)
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(options, forKey: .options)
        try box.encode(land, forKey: .land)
        try box.encode(scores, forKey: .scores)
        try box.encode(flags, forKey: .flags)
        if options.hasHummingbird {
            try box.encode(perches, forKey: .perches)
            try box.encode(tally, forKey: .tally)
        } else {
            let all = Landmark.allCases.count
            try box.encode(tally.indices.filter { $0 % all != Landmark.garden.rawValue }.map { tally[$0] }, forKey: .tally)
        }
        try box.encode(events, forKey: .events)
    }
}

public enum VeredasRules: MultiplayerRules {
    public typealias Options = VeredasOptions
    public typealias Move = VeredasMove

    public struct State: Codable, Equatable, Sendable {
        public internal(set) var table: VeredasTable
        /// Peças por vir; a próxima é a última da fase em que se está. Ninguém vê a ordem.
        var bag: [Int]
        /// A peça da vez, ou `nil` quando acabaram.
        public internal(set) var current: Int?
        public internal(set) var turn: Int
        /// Peças que não cabiam em lugar nenhum e saíram do jogo.
        public internal(set) var discarded: [Int] = []
        /// Em uma sala, o lugar de quem olha. `nil` fora dela, quando a pessoa é o lugar 0.
        var viewer: Int?

        /// O lugar de quem está neste Mac, contra o computador ou em uma sala.
        public var personSeat: Int { viewer ?? 0 }

        public var options: VeredasOptions { table.options }
        public var land: Landscape { table.land }
        /// Quantas faltam, sem contar a da vez.
        public var remaining: Int { bag.count }
        /// Quantas de cada tipo faltam. Todos sabem: é o conjunto menos o que já saiu.
        public var remainingByKind: [Int] {
            bag.reduce(into: Array(repeating: 0, count: Tile.all.count)) { $0[$1] += 1 }
        }

        public var winners: [Int] {
            let best = table.scores.max()!
            return table.scores.indices.filter { table.scores[$0] == best }
        }

        /// Tira a próxima peça que caiba em algum lugar.
        mutating func draw() {
            current = nil
            while let phase = bag.lazy.map({ Tile.all[$0].phase.rawValue }).min() {
                let kind = bag.remove(at: bag.lastIndex { Tile.all[$0].phase.rawValue == phase }!)
                if table.land.canPlace(kind) {
                    current = kind
                    return
                }
                discarded.append(kind)
            }
        }
    }

    /// O que se vê da cadeira: tudo, menos a ordem das peças que faltam.
    public struct Observation: Sendable {
        public let table: VeredasTable
        public let current: Int
        public let remainingByKind: [Int]
    }

    public static let rulesVersion = 1
    public static let defaultOptions = VeredasOptions.complete

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        struct InvalidOptions: Error {}
        guard options.isValid else { throw InvalidOptions() }
        var random = SeededGenerator(seed: seed)
        let turn = random.int(below: options.players)
        let bag = random.shuffled(Tile.all.indices.flatMap { kind in
            Array(repeating: kind, count: options.count(of: kind))
        })
        var state = State(table: VeredasTable(options: options), bag: bag, current: nil, turn: turn)
        state.draw()
        return state
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        guard let kind = state.current else { return nil }
        var next = state
        guard next.table.play(kind, move, by: state.turn) else { return nil }
        next.draw()
        if next.current == nil { next.table.finish() } else { next.turn = (state.turn + 1) % state.options.players }
        return next
    }

    public static func status(of state: State) -> GameStatus {
        guard state.current == nil else { return .playing }
        let winners = state.winners
        return .finished(winners.count == state.options.players ? .draw : .won(by: winners.map(Seat.init)))
    }

    /// Toda jogada mostra a próxima peça do saco, menos a última.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        old.bag.count != new.bag.count
    }

    public static func seatToMove(in state: State) -> Seat? { state.current == nil ? nil : Seat(state.turn) }

    public static func observation(of state: State, for seat: Seat) -> Observation {
        Observation(table: state.table, current: state.current ?? 0, remainingByKind: state.remainingByKind)
    }

    /// Todas as jogadas possíveis agora, em ordem fixa.
    public static func legalMoves(in state: State) -> [Move] {
        guard let kind = state.current else { return [] }
        return legalMoves(on: state.table, kind: kind, player: state.turn)
    }

    static func legalMoves(on table: VeredasTable, kind: Int, player: Int) -> [Move] {
        table.land.places(for: kind).flatMap { point, rotations in
            rotations.flatMap { rotation -> [Move] in
                let base = Move(point, rotation: rotation)
                var moves = [base] + claims(for: base, on: table, kind: kind, player: player).map {
                    Move(point, rotation: rotation, claim: $0)
                }
                if table.perch(of: player) != nil { moves.append(Move(point, rotation: rotation, flight: .returns)) }
                if table.hasBirdInHand(player), let nook = Tile.all[kind].nook {
                    moves.append(Move(point, rotation: rotation, claim: nook, flight: .lands))
                }
                return moves
            }
        }
    }

    /// Trechos em que o jogador da vez pode pôr uma bandeirinha se puser a peça ali.
    public static func claims(for move: Move, in state: State) -> [Int] {
        guard let kind = state.current, state.land.rotations(of: kind, at: move.point).contains(move.rotation)
        else { return [] }
        return claims(for: move, on: state.table, kind: kind, player: state.turn)
    }

    private static func claims(for move: Move, on table: VeredasTable, kind: Int, player: Int) -> [Int] {
        guard table.flags[player] > 0 else { return [] }
        var land = table.land
        let tile = land.place(kind, at: move.point, rotation: move.rotation)
        return land.claimable(tile: tile).filter {
            let landmark = Tile.all[kind].segments[$0].landmark
            return landmark != .garden && (table.options.scoresMeadows || landmark != .meadow)
        }
    }
}
