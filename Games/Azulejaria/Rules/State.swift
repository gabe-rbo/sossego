import Foundation
import SuiteCore

/// Uma casa que muda: `empty` apaga.
public struct Placement: Codable, Equatable, Sendable {
    public var cell: Int
    public var machine: Machine
    /// Lado da frente.
    public var facing: Int

    public init(_ cell: Int, _ machine: Machine, facing: Int = 0) {
        self.cell = cell
        self.machine = machine
        self.facing = facing & 3
    }
}

/// O que se melhora com moedas.
public enum Upgrade: Int, Codable, CaseIterable, Sendable {
    case belts, potteries, workshop

    static let prices = [80, 350, 1200, 4000]
    public static let topLevel = 4
}

/// Contas do que já passou pela fábrica. O barro é contado em quartos; o pigmento, em potes.
public struct Ledger: Codable, Equatable, Sendable {
    public internal(set) var clayMade = 0
    public internal(set) var clayDelivered = 0
    public internal(set) var clayBroken = 0
    public internal(set) var potsMade = 0
    public internal(set) var potsUsed = 0
    public internal(set) var potsBroken = 0
}

public struct AzulejariaOptions: Codable, Hashable, Sendable {
    public var demand: Demand
    /// Todas as ferramentas desde o começo e só encomendas sorteadas.
    public var isFree: Bool

    public init(demand: Demand = .normal, isFree: Bool = false) {
        self.demand = demand
        self.isFree = isFree
    }
}

public struct AzulejariaState: Equatable, Sendable {
    /// Lugares para peças em cada casa. Nos transportes, 0 e 1 são a primeira e a segunda metade; nas máquinas,
    /// 0 e 1 são as entradas, 2 e 3 as saídas.
    public static let slots = 4
    static let movedFlag: UInt8 = 4

    public let options: AzulejariaOptions
    /// Jazidas, no código de `Deposit`.
    public let ground: [UInt8]
    public internal(set) var machines: [Machine]
    public internal(set) var facings: [UInt8]
    public internal(set) var items: [Tile]
    /// De cada peça, o lado por onde entrou na casa e se andou na última batida.
    var traces: [UInt8]
    var turns: [UInt8]
    var charges: [UInt16]

    public internal(set) var clock = 0
    /// Passo da última batida, quando tudo anda junto.
    public internal(set) var beatAt = 0
    public internal(set) var levels = [0, 0, 0]
    public internal(set) var coins = 0
    public internal(set) var tools: Set<Machine>
    public internal(set) var order: Order
    /// Encomendas já entregues.
    public internal(set) var completed = 0
    public internal(set) var progress = 0
    public internal(set) var completedAt = -1000
    public internal(set) var ledger = Ledger()
    /// Peças da encomenda em cada um dos últimos períodos de dez segundos; o primeiro é o de agora.
    var recent = [0]
    /// Muda a cada mudança na planta.
    public internal(set) var revision = 0
    var random: SeededGenerator
    var wiring = Wiring()

    init(options: AzulejariaOptions, ground: [UInt8], random: SeededGenerator) {
        self.options = options
        self.ground = ground
        self.random = random
        machines = (0..<Plan.count).map { Plan.isDepot($0) ? .depot : .empty }
        facings = Array(repeating: 0, count: Plan.count)
        items = Array(repeating: .none, count: Plan.count * Self.slots)
        traces = Array(repeating: 0, count: Plan.count * Self.slots)
        turns = Array(repeating: 0, count: Plan.count)
        charges = Array(repeating: 0, count: Plan.count)
        tools = options.isFree ? Set(Machine.allCases).subtracting([.empty, .depot]) : Set(Order.starters)
        order = Order.campaign[0]
        order = nextOrder()
    }

    // MARK: Leitura

    public var seconds: Int { clock / 60 }
    public func level(_ upgrade: Upgrade) -> Int { levels[upgrade.rawValue] }

    /// Passos entre duas batidas.
    public var beat: Int { [15, 12, 10, 8, 6][level(.belts)] }

    /// Quanto da batida atual já passou, de 0 a 1.
    public func beatFraction(ahead: Double) -> Double { min(1, (Double(clock - beatAt) + ahead) / Double(beat)) }

    /// `nil` se já está no máximo.
    public func price(_ upgrade: Upgrade) -> Int? {
        let level = level(upgrade)
        return level < Upgrade.topLevel ? Upgrade.prices[level] * options.demand.price / 10 : nil
    }

    public func duration(_ machine: Machine) -> Int {
        machine.duration * [100, 80, 64, 50, 40][level(machine == .pottery ? .potteries : .workshop)] / 100
    }

    public func deposit(_ cell: Int) -> Deposit? { Deposit(code: ground[cell]) }

    public func item(_ cell: Int, _ slot: Int) -> Tile { items[cell * Self.slots + slot] }
    /// Lado por onde a peça entrou.
    public func entry(_ cell: Int, _ slot: Int) -> Int { Int(traces[cell * Self.slots + slot] & 3) }
    public func didMove(_ cell: Int, _ slot: Int) -> Bool { traces[cell * Self.slots + slot] & Self.movedFlag != 0 }
    /// Quanto da peça atual já está pronto, de 0 a 1.
    public func workDone(_ cell: Int) -> Double {
        let duration = duration(machines[cell])
        return duration == 0 ? 0 : min(1, Double(charges[cell]) / Double(duration))
    }

    /// Entregas da encomenda por minuto, pelos últimos períodos completos.
    public var perMinute: Int {
        let full = recent.dropFirst()
        return full.isEmpty ? 0 : full.reduce(0, +) * 6 / full.count
    }

    public var isInCampaign: Bool { !options.isFree && completed < Order.campaign.count }

    /// Por que uma máquina está parada.
    public enum Trouble: Equatable, Sendable {
        case noOutlet, missingInput(Int), doesNotFit
        /// Chegou barro onde vai pigmento, ou o contrário.
        case wrongItem
    }

    public func trouble(_ cell: Int) -> Trouble? {
        let machine = machines[cell]
        guard machine.duration > 0 else { return nil }
        if wiring.isReady, wiring.feeds[cell].contains(where: { feed in
            let waiting = item(feed.source, feed.slot)
            return !waiting.isNone && !accepts(waiting, cell, feed.target)
        }) { return .wrongItem }
        if !item(cell, 2).isNone || !item(cell, 3).isNone {
            // Saiu nesta batida ou na anterior: ainda não é um entupimento.
            return didMove(cell, 2) || didMove(cell, 3) ? nil : .noOutlet
        }
        switch machine {
        case .press, .mixer, .glazer:
            let a = item(cell, 0), b = item(cell, 1)
            if a.isNone != b.isNone { return .missingInput(a.isNone ? 0 : 1) }
            if machine == .press, !a.isNone, a.joined(with: b) == nil { return .doesNotFit }
            return nil
        default: return nil
        }
    }

    /// Barro, em quartos, e potes que estão na planta agora.
    public var onFloor: (clay: Int, pots: Int) {
        items.reduce(into: (0, 0)) { sum, item in
            sum.0 += item.quarterCount
            if item.isPot { sum.1 += 1 }
        }
    }

    // MARK: Encomendas

    mutating func nextOrder() -> Order {
        if isInCampaign {
            let order = Order.campaign[completed]
            return Order(order.title, order.tile, max(5, order.amount * options.demand.amount / 10), unlocks: order.unlocks)
        }
        let index = options.isFree ? completed : completed - Order.campaign.count
        let base = options.isFree ? 60 + 25 * index : 500 + 60 * index
        let title = Order.places[random.int(below: Order.places.count)]
        return Order(title, Order.randomTile(difficulty: options.isFree ? index : 12 + index, &random), min(3000, base) * options.demand.amount / 10)
    }

    mutating func complete() {
        completed += 1
        tools.formUnion(order.unlocks)
        order = nextOrder()
        progress = 0
        recent = [0]
        completedAt = clock
    }
}

extension Order {
    static let places = [
        "Casa do músico", "Escadaria da matriz", "Café da estação", "Pátio do colégio", "Farmácia do canto", "Vila dos ferroviários",
        "Chafariz da feira", "Pensão da Rosa", "Clube de remo", "Sorveteria do porto", "Oficina do relojoeiro", "Muro do jardim",
    ]

    /// Uma peça possível, mais trabalhosa conforme `difficulty` cresce.
    public static func randomTile(difficulty: Int, _ random: inout SeededGenerator) -> Tile {
        func quarter() -> Tile.Quarter {
            let glazes = difficulty < 3 ? [0, 1, 2] : difficulty < 8 ? [0, 1, 2, 3, 4] : [1, 2, 3, 4, 5, 6, 7]
            return .init(motif: 1 + random.int(below: 4), glaze: glazes[random.int(below: glazes.count)])
        }
        func layer(sparse: Bool) -> [Tile.Quarter?] {
            let a = quarter(), b = quarter()
            switch random.int(below: sparse ? 4 : 3) {
            case 0: return [a, a, a, a]
            case 1: return [a, a, b, b]
            case 2: return difficulty < 4 ? [b, b, a, a] : [a, b, a, b]
            default: return [a, nil, a, nil]
            }
        }
        while true {
            let isDouble = difficulty >= 5 && random.int(below: 3) < (difficulty < 15 ? 1 : 2)
            let tile = Tile(layers: isDouble ? [layer(sparse: false), layer(sparse: true)] : [layer(sparse: difficulty > 1)])
            if isPossible(tile) { return tile }
        }
    }
}

// MARK: Salvar

/// A planta tem milhares de casas quase todas vazias: vai em bytes, e só as peças que existem.
extension AzulejariaState: Codable {
    private enum Key: String, CodingKey {
        case options, ground, machines, facings, places, tiles, traces, turns, charges
        case clock, beatAt, levels, coins, tools, order, completed, progress, completedAt, ledger, recent, revision, random
    }

    private static func bytes<T: FixedWidthInteger>(_ values: [T]) -> Data {
        Data(values.flatMap { value in withUnsafeBytes(of: value.littleEndian) { Array($0) } })
    }

    private static func values<T: FixedWidthInteger>(_ data: Data, count: Int, key: Key, _ box: KeyedDecodingContainer<Key>) throws -> [T] {
        let size = MemoryLayout<T>.size, raw = [UInt8](data)
        guard raw.count == count * size else {
            throw DecodingError.dataCorruptedError(forKey: key, in: box, debugDescription: "tamanho errado")
        }
        return (0..<count).map { index in
            (0..<size).reduce(T(0)) { $0 | T(truncatingIfNeeded: raw[index * size + $1]) << T($1 * 8) }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: Key.self)
        let places = items.indices.filter { !items[$0].isNone }
        try box.encode(options, forKey: .options)
        try box.encode(Data(ground), forKey: .ground)
        try box.encode(Data(machines.map(\.rawValue)), forKey: .machines)
        try box.encode(Data(facings), forKey: .facings)
        try box.encode(Self.bytes(places.map { UInt16($0) }), forKey: .places)
        try box.encode(Self.bytes(places.map { items[$0].bits }), forKey: .tiles)
        try box.encode(Data(places.map { traces[$0] }), forKey: .traces)
        try box.encode(Data(turns), forKey: .turns)
        try box.encode(Self.bytes(charges), forKey: .charges)
        try box.encode(clock, forKey: .clock)
        try box.encode(beatAt, forKey: .beatAt)
        try box.encode(levels, forKey: .levels)
        try box.encode(coins, forKey: .coins)
        try box.encode(tools.sorted { $0.rawValue < $1.rawValue }, forKey: .tools)
        try box.encode(order, forKey: .order)
        try box.encode(completed, forKey: .completed)
        try box.encode(progress, forKey: .progress)
        try box.encode(completedAt, forKey: .completedAt)
        try box.encode(ledger, forKey: .ledger)
        try box.encode(recent, forKey: .recent)
        try box.encode(revision, forKey: .revision)
        try box.encode(random, forKey: .random)
    }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        func read<T: FixedWidthInteger>(_ key: Key, _ count: Int = Plan.count) throws -> [T] {
            try Self.values(box.decode(Data.self, forKey: key), count: count, key: key, box)
        }
        func broken(_ key: Key) -> DecodingError {
            .dataCorruptedError(forKey: key, in: box, debugDescription: "valor impossível")
        }
        options = try box.decode(AzulejariaOptions.self, forKey: .options)
        ground = try read(.ground)
        let codes: [UInt8] = try read(.machines)
        machines = try codes.map {
            guard let machine = Machine(rawValue: $0) else { throw broken(.machines) }
            return machine
        }
        facings = try read(.facings)
        turns = try read(.turns)
        charges = try read(.charges)
        let traced = try box.decode(Data.self, forKey: .traces)
        let places: [UInt16] = try read(.places, traced.count), tiles: [UInt64] = try read(.tiles, traced.count)
        items = Array(repeating: .none, count: Plan.count * Self.slots)
        traces = Array(repeating: 0, count: Plan.count * Self.slots)
        for (place, (tile, trace)) in zip(places, zip(tiles, traced)) {
            guard items.indices.contains(Int(place)) else { throw broken(.places) }
            items[Int(place)] = Tile(bits: tile)
            traces[Int(place)] = trace
        }
        clock = try box.decode(Int.self, forKey: .clock)
        beatAt = try box.decode(Int.self, forKey: .beatAt)
        levels = try box.decode([Int].self, forKey: .levels)
        guard levels.count == Upgrade.allCases.count, levels.allSatisfy({ 0...Upgrade.topLevel ~= $0 }) else { throw broken(.levels) }
        guard facings.allSatisfy({ $0 < 4 }) else { throw broken(.facings) }
        coins = try box.decode(Int.self, forKey: .coins)
        tools = Set(try box.decode([Machine].self, forKey: .tools))
        order = try box.decode(Order.self, forKey: .order)
        completed = try box.decode(Int.self, forKey: .completed)
        progress = try box.decode(Int.self, forKey: .progress)
        completedAt = try box.decode(Int.self, forKey: .completedAt)
        ledger = try box.decode(Ledger.self, forKey: .ledger)
        recent = try box.decode([Int].self, forKey: .recent)
        revision = try box.decode(Int.self, forKey: .revision)
        random = try box.decode(SeededGenerator.self, forKey: .random)
    }
}
