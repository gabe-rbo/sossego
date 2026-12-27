import SuiteCore

/// Contagem de cartas de cada carga, meio byte por tipo. O lugar 6 é a madrinha, que vale por qualquer uma.
public struct Load: Codable, Hashable, Sendable {
    public static let cargos = 6
    /// A mula madrinha, que as outras seguem: serve no lugar de qualquer carga.
    public static let lead = 6

    var bits: UInt32 = 0

    public init() {}

    public init(_ counts: [Int]) {
        for (kind, count) in counts.enumerated() { self[kind] = count }
    }

    public subscript(_ kind: Int) -> Int {
        @inline(__always) get { Int(bits >> UInt32(kind * 4) & 15) }
        @inline(__always) set {
            let shift = UInt32(kind * 4)
            bits = bits & ~(15 << shift) | UInt32(truncatingIfNeeded: newValue & 15) << shift
        }
    }

    public var total: Int {
        var sum = 0, rest = bits
        while rest != 0 {
            sum += Int(rest & 15)
            rest >>= 4
        }
        return sum
    }

    public var isEmpty: Bool { bits == 0 }

    static func + (a: Load, b: Load) -> Load {
        var sum = a
        sum.bits += b.bits
        return sum
    }

    static func - (a: Load, b: Load) -> Load {
        var rest = a
        rest.bits -= b.bits
        return rest
    }

    func covers(_ other: Load) -> Bool { (0...Self.lead).allSatisfy { self[$0] >= other[$0] } }

    /// Só o que há nas duas.
    func common(_ other: Load) -> Load {
        var common = Load()
        for kind in 0...Self.lead { common[kind] = min(self[kind], other[kind]) }
        return common
    }
}

/// Um tropeiro: as cartas, as encomendas, as mulas que restam e os pontos das trilhas.
public struct TropeadaPlayer: Codable, Hashable, Sendable {
    /// `nil` se quem olha não pode ver a mão.
    public internal(set) var hand: Load? = Load()
    public internal(set) var handCount = 0
    /// Cartas que ele pegou abertas e que ainda não gastou com certeza: qualquer um na mesa lembraria.
    public internal(set) var shown = Load()
    /// `nil` se quem olha não pode ver as encomendas.
    public internal(set) var orders: [Int]? = []
    public internal(set) var orderCount = 0
    public internal(set) var mules: Int
    /// Pontos das trilhas abertas.
    public internal(set) var points = 0
}

/// Em que pé está a vez.
public enum TropeadaPhase: Codable, Hashable, Sendable {
    /// Escolher encomendas entre estas, ficando com pelo menos `keep`. Só quem escolhe vê quais são.
    case choosing(offer: [Int]?, count: Int, keep: Int)
    case turn
    /// Já pegou uma carta e falta a segunda.
    case secondDraw
}

/// Tudo o que um lugar vê na mesa.
public struct TropeadaTable: Codable, Hashable, Sendable {
    /// Quantas cartas há de cada tipo.
    public static let deck = Load([14, 14, 14, 14, 14, 14, 12])
    public static let trailBonus = 8
    /// Com tantas mulas ou menos, começa a última volta.
    public static let fewMules = 2
    /// Madrinhas abertas que obrigam a trocar a fileira.
    static let crowdedLeads = 3

    public internal(set) var players: [TropeadaPlayer]
    /// De quem é cada trilha.
    public internal(set) var owners: [Int?]
    /// As cinco cartas abertas. `nil` se o monte acabou.
    public internal(set) var market: [Int?]
    public internal(set) var deckCount: Int
    /// As cartas gastas, à vista de todos.
    public internal(set) var discard = Load()
    public internal(set) var orderDeckCount: Int
    public internal(set) var phase: TropeadaPhase
    public internal(set) var turn = 0
    /// Vezes que faltam para o fim, contando a atual. `nil` antes da última volta.
    public internal(set) var turnsLeft: Int?
    public internal(set) var isOver = false
    var passes = 0

    // MARK: Trilhas

    /// Com dois ou três tropeiros, abrir uma trilha dupla fecha a outra.
    public func isOpen(_ trail: Int) -> Bool {
        guard owners[trail] == nil else { return false }
        guard let twin = TropeadaMap.trails[trail].twin, let owner = owners[twin] else { return true }
        return players.count == 4 && owner != turn
    }

    /// Se este tropeiro poderia vir a abrir a trilha, sem olhar as cartas.
    func isOpen(_ trail: Int, for seat: Int) -> Bool {
        guard owners[trail] == nil else { return false }
        guard let twin = TropeadaMap.trails[trail].twin, let owner = owners[twin] else { return true }
        return players.count == 4 && owner != seat
    }

    /// Todos os jeitos de pagar uma trilha com a mão de quem joga, do que gasta menos madrinhas ao que gasta mais.
    public func payments(for trail: Int) -> [Load] {
        guard !isOver, phase == .turn, isOpen(trail), let hand = players[turn].hand else { return [] }
        let length = TropeadaMap.trails[trail].length
        guard length <= players[turn].mules else { return [] }
        var payments: [Load] = []
        for leads in 0...min(length, hand[Load.lead]) {
            for cargo in 0..<Load.cargos {
                if let asked = TropeadaMap.trails[trail].cargo, asked != cargo { continue }
                guard hand[cargo] >= length - leads else { continue }
                var load = Load()
                load[Load.lead] = leads
                load[cargo] = length - leads
                if !payments.contains(load) { payments.append(load) }
            }
        }
        return payments
    }

    // MARK: Compra de cartas

    public var canDrawDeck: Bool {
        !isOver && (phase == .turn || phase == .secondDraw) && deckCount + discard.total > 0
    }

    /// A madrinha aberta vale pela vez inteira, então não pode ser a segunda carta.
    public func canDraw(open slot: Int) -> Bool {
        guard !isOver, market.indices.contains(slot), let card = market[slot] else { return false }
        return phase == .turn || (phase == .secondDraw && card != Load.lead)
    }

    public var canAskOrders: Bool { !isOver && phase == .turn && orderDeckCount > 0 }

    /// Não há nada a fazer além de passar.
    public var mustPass: Bool {
        guard !isOver, phase == .turn, !canDrawDeck, !canAskOrders, market.allSatisfy({ $0 == nil }) else { return false }
        return !TropeadaMap.trails.indices.contains { !payments(for: $0).isEmpty }
    }

    func isLegal(_ move: TropeadaRules.Move) -> Bool {
        guard !isOver else { return false }
        switch move {
        case .drawDeck: return canDrawDeck
        case .drawOpen(let slot): return canDraw(open: slot)
        case let .open(trail, payment):
            return TropeadaMap.trails.indices.contains(trail) && payments(for: trail).contains(payment)
        case .askOrders: return canAskOrders
        case .keep(let orders):
            guard case let .choosing(offer?, _, keep) = phase else { return false }
            return orders.count >= keep && Set(orders).count == orders.count && orders == orders.sorted()
                && orders.allSatisfy(offer.contains)
        case .pass: return mustPass
        }
    }

    // MARK: Contas

    /// Se as trilhas de um tropeiro ligam as duas vilas.
    public func isJoined(_ from: Int, _ to: Int, by seat: Int) -> Bool {
        var seen: UInt32 = 1 << UInt32(from), stack = [from]
        while let town = stack.popLast() {
            if town == to { return true }
            for trail in TropeadaMap.trailsByTown[town] where owners[trail] == seat {
                let next = TropeadaMap.trails[trail].other(town)
                if seen & 1 << UInt32(next) == 0 {
                    seen |= 1 << UInt32(next)
                    stack.append(next)
                }
            }
        }
        return false
    }

    public func isDone(_ order: Int, by seat: Int) -> Bool {
        isJoined(TropeadaMap.orders[order].from, TropeadaMap.orders[order].to, by: seat)
    }

    /// As mulas na maior tropeada: um caminho que pode voltar a uma vila, mas não repete trilha.
    public func longestTrail(of seat: Int) -> Int {
        var used = Set<Int>(), best = 0
        func walk(_ town: Int, _ length: Int) {
            best = max(best, length)
            for trail in TropeadaMap.trailsByTown[town] where owners[trail] == seat && !used.contains(trail) {
                used.insert(trail)
                walk(TropeadaMap.trails[trail].other(town), length + TropeadaMap.trails[trail].length)
                used.remove(trail)
            }
        }
        for town in TropeadaMap.towns.indices { walk(town, 0) }
        return best
    }
}
