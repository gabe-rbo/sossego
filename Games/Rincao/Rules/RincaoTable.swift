/// Uma troca vista por quem propõe: entrega `give` e recebe `take`.
public struct Offer: Codable, Hashable, Sendable {
    public var give: Goods
    public var take: Goods

    public init(give: Goods, take: Goods) {
        self.give = give
        self.take = take
    }

    /// Ninguém dá de graça, nem troca uma coisa por ela mesma.
    public var isSensible: Bool {
        !give.isEmpty && !take.isEmpty && !give.hasNegative && !take.hasNegative
            && Good.allCases.allSatisfy { give[$0] == 0 || take[$0] == 0 }
            && give.total <= Supply.bank && take.total <= Supply.bank
    }
}

public enum Reply: Codable, Hashable, Sendable {
    case yes, no
    /// Outros termos, ainda do ponto de vista de quem propôs.
    case counter(Offer)
}

public enum Phase: Codable, Equatable, Sendable {
    /// Fundação: um rancho, e depois uma estrada que sai dele.
    case foundRanch
    case foundRoad(from: Int)
    case roll
    /// Quantos bens cada um ainda precisa entregar ao redemoinho.
    case discard([Int])
    /// Quem está na vez leva o Saci para outro terreno.
    case haunt
    case main
    case freeRoads(Int)
    /// Uma proposta na mesa. `nil` é quem ainda não respondeu.
    case answer(Offer, [Reply?])
    /// Todos responderam e alguém topou ou fez outra proposta.
    case choose(Offer, [Reply?])
    case over(winner: Int)
}

/// O que todos viram acontecer. A tela conta a partida por aqui.
public enum Happening: Codable, Equatable, Sendable {
    case rolled(Int, Int, Int)
    case gained(Int, Goods)
    /// O armazém não tinha para todos.
    case shortage(Good)
    case built(Int, Building)
    case boughtCard(Int)
    case played(Int, Card)
    case tookAll(Int, Good, Int)
    case tookFromStore(Int, Goods)
    case lost(Int, Goods)
    case moved(Int, tile: Int)
    case stole(Int, from: Int)
    case exchanged(Int, Offer)
    case offered(Int, Offer)
    case replied(Int, Reply)
    case traded(Int, with: Int, Offer)
    case longRoad(Int?)
    case manySieves(Int)
    case won(Int)

    public enum Building: Codable, Sendable { case road, ranch, town }
}

public struct Harbor: Codable, Equatable, Sendable {
    public var edge: Int
    /// O bem que troca dois por um. Sem ele, troca três por um de qualquer bem.
    public var good: Good?
}

/// Tudo o que está à vista de todos.
public struct RincaoTable: Codable, Equatable, Sendable {
    public let options: RincaoOptions
    /// O bem de cada terreno. O lajedo não dá nada.
    public let lands: [Good?]
    /// O número de cada terreno, e zero no lajedo.
    public let numbers: [Int]
    public let ports: [Harbor]

    public internal(set) var saci: Int
    /// Em cada canto: -1 vazio, ou `2 × lugar`, mais 1 se é vila.
    var buildings: [Int8]
    /// Em cada beira: -1 vazia ou o lugar do dono.
    var roads: [Int8]
    public internal(set) var bank = Goods.each(Supply.bank)
    public internal(set) var deckCount = 25
    /// Bens na mão de cada um.
    public internal(set) var handSizes: [Int]
    /// Cartas ainda não jogadas de cada um.
    public internal(set) var cardCounts: [Int]
    public internal(set) var sieves: [Int]
    public internal(set) var roadLengths: [Int]
    public internal(set) var longRoadHolder: Int?
    public internal(set) var sieveHolder: Int?
    public internal(set) var ranchCount: [Int]
    public internal(set) var townCount: [Int]
    public internal(set) var roadCount: [Int]
    /// Chance em 36 de cada bem sair para cada um, sem contar o Saci.
    var income: [SIMD8<Float>]
    /// Por quantos de cada bem o armazém dá um.
    var rates: [SIMD8<Float>]

    public internal(set) var first: Int
    public internal(set) var turn: Int
    public internal(set) var phase = Phase.foundRanch
    public internal(set) var hasRolled = false
    public internal(set) var hasPlayedCard = false
    /// Propostas feitas nesta vez, para ninguém repetir a mesma.
    public internal(set) var offers: [Offer] = []
    /// Vezes jogadas desde a fundação.
    public internal(set) var turns = 0
    public internal(set) var dice: [Int] = []
    /// Os últimos acontecimentos, do mais antigo ao mais novo, e quantos houve ao todo.
    public internal(set) var news: [Happening] = []
    public internal(set) var newsCount = 0
    /// Desligado nas partidas imaginadas pelo computador, para serem rápidas.
    var keepsNews = true

    init(options: RincaoOptions, lands: [Good?], numbers: [Int], ports: [Harbor], first: Int) {
        let terrain = options.map.terrain, seats = options.players
        self.options = options
        self.lands = lands
        self.numbers = numbers
        self.ports = ports
        self.first = first
        turn = first
        saci = lands.firstIndex(of: nil) ?? 0
        buildings = Array(repeating: -1, count: terrain.corners.count)
        roads = Array(repeating: -1, count: terrain.ends.count)
        let zeros = Array(repeating: 0, count: seats)
        (handSizes, cardCounts, sieves, roadLengths, ranchCount, townCount, roadCount) = (zeros, zeros, zeros, zeros, zeros, zeros, zeros)
        income = Array(repeating: .zero, count: seats)
        rates = Array(repeating: SIMD8(4, 4, 4, 4, 4, 4, 4, 4), count: seats)
    }

    // MARK: Consulta

    public var terrain: Terrain { options.map.terrain }
    public var seats: Range<Int> { 0..<options.players }

    public func owner(ofCorner corner: Int) -> Int? { buildings[corner] < 0 ? nil : Int(buildings[corner]) / 2 }
    public func isTown(_ corner: Int) -> Bool { buildings[corner] >= 0 && buildings[corner] % 2 == 1 }
    public func owner(ofEdge edge: Int) -> Int? { roads[edge] < 0 ? nil : Int(roads[edge]) }

    /// Os pontos que todos veem. As festas ficam escondidas.
    public func points(_ seat: Int) -> Int {
        ranchCount[seat] + 2 * townCount[seat] + (longRoadHolder == seat ? 2 : 0) + (sieveHolder == seat ? 2 : 0)
    }

    public func rate(_ seat: Int, _ good: Good) -> Int { Int(rates[seat][good.rawValue]) }

    /// Quem está decidindo agora.
    public var decider: Int? {
        switch phase {
        case .over: nil
        case .discard(let owed): after(turn - 1).first { owed[$0] > 0 }
        case .answer(_, let replies): after(turn).first { $0 != turn && replies[$0] == nil }
        default: turn
        }
    }

    /// Todos os lugares, começando pelo que vem depois de `seat`.
    func after(_ seat: Int) -> [Int] { seats.map { (seat + 1 + $0 + options.players) % options.players } }

    public var isFounding: Bool {
        switch phase {
        case .foundRanch, .foundRoad: true
        default: false
        }
    }

    // MARK: Onde se pode construir

    /// Vazio e sem nenhuma construção nos cantos ao lado.
    public func isOpen(_ corner: Int) -> Bool {
        guard buildings[corner] < 0 else { return false }
        let next = terrain.nextToCorner[corner]
        for slot in 0..<3 where next[slot] >= 0 && buildings[next[slot]] >= 0 { return false }
        return true
    }

    func hasRoad(_ seat: Int, at corner: Int) -> Bool {
        let edges = terrain.edgesOfCorner[corner]
        for slot in 0..<3 where edges[slot] >= 0 && Int(roads[edges[slot]]) == seat { return true }
        return false
    }

    /// Lugares para um rancho novo, sem olhar o preço.
    public func ranchSpots(_ seat: Int) -> [Int] {
        guard ranchCount[seat] < Supply.ranches else { return [] }
        return buildings.indices.filter { isOpen($0) && hasRoad(seat, at: $0) }
    }

    public func townSpots(_ seat: Int) -> [Int] {
        guard townCount[seat] < Supply.towns else { return [] }
        return buildings.indices.filter { Int(buildings[$0]) == 2 * seat }
    }

    /// Uma estrada continua outra sua ou sai de uma construção sua, e não atravessa a de ninguém.
    public func canPave(_ seat: Int, _ edge: Int) -> Bool {
        guard roads[edge] < 0, roadCount[seat] < Supply.roads else { return false }
        for side in 0..<2 {
            let corner = terrain.ends[edge][side]
            if let owner = owner(ofCorner: corner) {
                if owner == seat { return true }
            } else if hasRoad(seat, at: corner) { return true }
        }
        return false
    }

    public func roadSpots(_ seat: Int) -> [Int] { roads.indices.filter { canPave(seat, $0) } }

    /// Para onde o Saci pode ir.
    public var hauntable: [Int] {
        let others = lands.indices.filter { $0 != saci }
        guard options.sparesBeginners else { return others }
        let allowed = others.filter { tile in neighbors(ofTile: tile).allSatisfy { $0 == turn || points($0) > 2 } }
        return allowed.isEmpty ? others : allowed
    }

    /// Quem tem construção em volta de um terreno.
    public func neighbors(ofTile tile: Int) -> [Int] {
        var found: [Int] = []
        let ring = terrain.cornersOfTile[tile]
        for index in 0..<6 {
            if let owner = owner(ofCorner: ring[index]), !found.contains(owner) { found.append(owner) }
        }
        return found.sorted()
    }

    /// De quem dá para tirar um bem naquele terreno.
    public func victims(at tile: Int) -> [Int] { neighbors(ofTile: tile).filter { $0 != turn && handSizes[$0] > 0 } }

    // MARK: Mudanças

    mutating func tell(_ event: Happening) {
        guard keepsNews else { return }
        news.append(event)
        if news.count > 24 { news.removeFirst() }
        newsCount += 1
    }

    static func chance(_ number: Int) -> Float { number == 0 ? 0 : Float(6 - abs(7 - number)) }

    mutating func addIncome(_ seat: Int, at corner: Int) {
        let around = terrain.tilesOfCorner[corner]
        for slot in 0..<3 where around[slot] >= 0 {
            if let good = lands[around[slot]] { income[seat][good.rawValue] += Self.chance(numbers[around[slot]]) }
        }
    }

    mutating func putRanch(_ seat: Int, _ corner: Int) {
        buildings[corner] = Int8(2 * seat)
        ranchCount[seat] += 1
        addIncome(seat, at: corner)
        for port in ports where terrain.ends[port.edge][0] == corner || terrain.ends[port.edge][1] == corner {
            if let good = port.good { rates[seat][good.rawValue] = 2 } else {
                rates[seat] = pointwiseMin(rates[seat], SIMD8(repeating: 3))
            }
        }
        // Um rancho no meio da estrada de alguém a corta.
        let edges = terrain.edgesOfCorner[corner]
        var cut: Int?
        for slot in 0..<3 where edges[slot] >= 0 && roads[edges[slot]] >= 0 && Int(roads[edges[slot]]) != seat {
            cut = Int(roads[edges[slot]])
        }
        if let cut {
            roadLengths[cut] = roadLength(cut)
            awardLongRoad()
        }
    }

    mutating func putTown(_ seat: Int, _ corner: Int) {
        buildings[corner] += 1
        ranchCount[seat] -= 1
        townCount[seat] += 1
        addIncome(seat, at: corner)
    }

    mutating func putRoad(_ seat: Int, _ edge: Int) {
        roads[edge] = Int8(seat)
        roadCount[seat] += 1
        roadLengths[seat] = roadLength(seat)
        awardLongRoad()
    }

    /// A maior estrada contínua: sem repetir trecho nem passar por construção alheia.
    func roadLength(_ seat: Int) -> Int {
        let terrain = terrain
        var longest = 0
        func walk(_ corner: Int, _ used: UInt128, _ length: Int) {
            longest = max(longest, length)
            // Pode acabar na construção de outro, mas não seguir além dela.
            if length > 0, buildings[corner] >= 0, Int(buildings[corner]) / 2 != seat { return }
            let edges = terrain.edgesOfCorner[corner], next = terrain.nextToCorner[corner]
            for slot in 0..<3 where edges[slot] >= 0 && Int(roads[edges[slot]]) == seat {
                let bit = UInt128(1) << UInt128(edges[slot])
                if used & bit == 0 { walk(next[slot], used | bit, length + 1) }
            }
        }
        for corner in buildings.indices where hasRoad(seat, at: corner) { walk(corner, 0, 0) }
        return longest
    }

    /// Quem já tem o título só o perde para uma estrada maior ou se a sua for cortada. Sem um líder só, fica vago.
    mutating func awardLongRoad() {
        let best = roadLengths.max() ?? 0
        let old = longRoadHolder
        if best < Supply.longRoad {
            longRoadHolder = nil
        } else if old.map({ roadLengths[$0] == best }) != true {
            let leaders = seats.filter { roadLengths[$0] == best }
            longRoadHolder = leaders.count == 1 ? leaders[0] : nil
        }
        if longRoadHolder != old { tell(.longRoad(longRoadHolder)) }
    }

    mutating func addSieve(_ seat: Int) {
        sieves[seat] += 1
        guard sieves[seat] >= Supply.manySieves, sieveHolder != seat,
              sieveHolder.map({ sieves[seat] > sieves[$0] }) ?? true else { return }
        sieveHolder = seat
        tell(.manySieves(seat))
    }
}
