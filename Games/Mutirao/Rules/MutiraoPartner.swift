import Foundation
import SuiteCore

/// Quanto pesa cada coisa quando o parceiro compara posições. Pontos a menos são melhores.
@_spi(Tuning) public struct PartnerWeights: Sendable {
    /// Um surto que deve acontecer.
    public var outbreak = 20.0
    public var cube = 0.55
    /// Uma cura que falta, e cada carta que falta para a pessoa mais perto dela.
    public var cure = 34.0
    public var card = 9.0
    /// Quanto a pressa cresce até o monte acabar.
    public var haste = 4.0
    /// Quanto custa a mesma pessoa juntar duas cores.
    public var crowd = 6.0
    /// Quanto um surto a mais assusta quando já houve muitos. Com zero, todos valem igual.
    public var fear = 0.0
    /// Estar longe do posto com as cartas na mão, ou de quem pode passar a carta que falta.
    public var travel = 1.3
    public var reach = 0.6
    /// Com quantas cartas faltando já vale procurar quem as tenha.
    public var near = 3
    public var aid = 3.5
    /// Quantos planos sobrevivem a cada ação.
    public var width = 25

    public init() {}
}

/// O parceiro do computador. Pensa na vez inteira: junta sequências de ações, fica com as melhores e compara onde cada uma deixa
/// a mesa. Só sabe o que todos sabem.
public struct MutiraoPartner: ComputerPlayer {
    public typealias Rules = MutiraoRules
    public typealias State = MutiraoRules.State
    public typealias Move = MutiraoRules.Move

    private let weights: PartnerWeights

    public init() { weights = PartnerWeights() }
    @_spi(Tuning) public init(weights: PartnerWeights) { self.weights = weights }

    public func chooseMove(from observation: Rules.Observation, seat _: Seat, random: inout SeededGenerator) throws -> Move {
        var table = observation.table
        table.log = []
        let outlook = Outlook(table)
        guard let me = table.decider else { return .draw }
        switch table.phase {
        case .discard: return best(discards(table, me), table, outlook)
        case .infect: return best([.infect] + rescues(table, me, outlook), table, outlook)
        case .act: return try plan(table, me, outlook)
        case .over: return .draw
        }
    }

    // MARK: Planejar

    private struct Plan {
        var table: State
        var first: Move?
        var cost: Double
    }

    private func plan(_ table: State, _ me: Int, _ outlook: Outlook) throws -> Move {
        // Parar agora também é um plano.
        var top = Plan(table: table, first: nil, cost: cost(table, outlook) + 0.02), beam = [top]
        while !beam.isEmpty {
            try Task.checkCancellation()
            var seen = Set<Key>(), next: [Plan] = []
            for plan in beam {
                for move in ideas(plan.table, me, outlook) {
                    guard var table = Rules.applying(move, to: plan.table) else { continue }
                    table.log = []
                    guard seen.insert(Key(table)).inserted else { continue }
                    let first = plan.first ?? move
                    if table.ending == .won { return first }
                    // Quem recebeu cartas demais joga uma fora; o plano para ali.
                    let cost = cost(table, outlook)
                    let found = Plan(table: table, first: first, cost: cost)
                    if cost < top.cost - 1e-9 { top = found }
                    if table.phase == .act, table.actions > 0 { next.append(found) }
                }
            }
            next.sort { $0.cost < $1.cost }
            beam = Array(next.prefix(weights.width))
        }
        return top.first ?? .draw
    }

    /// O que distingue uma posição da outra dentro da mesma vez.
    private struct Key: Hashable {
        let places: [City], hands: [[Card]], cases: [UInt8], posts: UInt64, remedies: [Rules.Remedy], actions: Int
        init(_ table: State) {
            places = table.places
            hands = table.hands
            cases = table.cases
            posts = table.postBits
            remedies = table.remedies
            actions = table.actions
        }
    }

    /// As jogadas que valem a pena olhar. Voos caros só vão a lugares que interessam.
    private func ideas(_ table: State, _ me: Int, _ outlook: Outlook) -> [Move] {
        guard table.phase == .act, table.actions > 0 else { return [] }
        let hand = table.hands[me], here = table.places[me], role = table.roles[me]
        var moves: [Move] = Disease.allCases.filter { table.cases($0, in: here) > 0 }.map(Move.treat)
        moves += here.neighbors.map(Move.drive)
        if role == .driver { moves += City.all.filter { here.distance(to: $0) == 2 }.map(Move.drive) }
        if table.hasPost(here) {
            for disease in Disease.allCases where table.remedies[disease.rawValue] == .none
                && table.cards(disease, of: me).count >= table.cardsNeeded(by: me) { moves.append(.cure(disease)) }
            moves += table.posts.filter { $0 != here }.map(Move.shuttle)
        } else if table.postsLeft > 0, role == .builder || hand.contains(Card(here)) {
            moves.append(.build)
        }
        for other in 0..<table.players where other != me && table.places[other] == here {
            moves += hand.filter { table.canHand($0, from: me, to: other) }.map { .give($0, other) }
            // Só pega carta de outro parceiro: a mão de uma pessoa é decisão dela.
            if !table.people.contains(other) {
                moves += table.hands[other].filter { table.canHand($0, from: other, to: me) }.map { .take($0, other) }
            }
        }
        moves += hand.compactMap(\.city).filter { $0 != here && here.distance(to: $0) > 1 }.map(Move.fly)
        lazy var targets = outlook.urgent(table).union(table.posts).union(table.places).subtracting([here])
            .filter { here.distance(to: $0) > 2 }.sorted { $0.rawValue < $1.rawValue }
        if hand.contains(Card(here)) { moves += targets.map(Move.charter) }
        if role == .pilot, let spare = spareCard(table, me) { moves += targets.map { .lift($0, spare) } }
        if hand.contains(Card(.ride)) { moves += targets.map { .aid(.ride, $0) } }
        if hand.contains(Card(.shift)), table.actions == 1 { moves.append(.aid(.shift, nil)) }
        return moves
    }

    /// A carta que menos falta faz.
    private func spareCard(_ table: State, _ me: Int) -> Card? {
        table.hands[me].filter { $0.city != nil }.min { a, b in
            func worth(_ card: Card) -> Double {
                let disease = card.disease!
                guard table.remedies[disease.rawValue] == .none else { return -1 }
                return Double(table.cards(disease, of: me).count)
            }
            return worth(a) < worth(b)
        }
    }

    // MARK: Descartar e socorrer

    private func discards(_ table: State, _ me: Int) -> [Move] {
        table.hands[me].map(Move.discard) + rescues(table, me, Outlook(table))
    }

    /// Ajudas que valem depois das ações: noite tranquila, vacina e verba.
    private func rescues(_ table: State, _ me: Int, _ outlook: Outlook) -> [Move] {
        let hand = table.hands[me]
        var moves: [Move] = []
        if hand.contains(Card(.calm)), !table.isCalm { moves.append(.aid(.calm, nil)) }
        if hand.contains(Card(.vaccine)) { moves += table.threatDiscard.map { .aid(.vaccine, $0) } }
        if hand.contains(Card(.grant)), table.postsLeft > 0 {
            moves += City.all.filter { !table.hasPost($0) }.map { .aid(.grant, $0) }
        }
        return moves
    }

    private func best(_ moves: [Move], _ table: State, _ outlook: Outlook) -> Move {
        var choice = (move: moves[0], cost: Double.infinity)
        for move in moves {
            // O contágio é sorteado: compara com a mesa como está.
            var next = table
            if move != .infect {
                guard let after = Rules.applying(move, to: table) else { continue }
                next = after
            }
            let cost = cost(next, move == .infect ? outlook : Outlook(next))
            if cost < choice.cost - 1e-9 { choice = (move, cost) }
        }
        return choice.move
    }

    // MARK: Avaliar

    func cost(_ table: State, _ outlook: Outlook) -> Double {
        if table.ending == .won { return -1000 }
        let base = 1 / (1 + weights.fear)
        func price(_ count: Int) -> Double { weights.outbreak * base * (1 + weights.fear * Double(count) / 4) }
        var sum = (0..<table.outbreaks).reduce(0) { $0 + price($1) }
        // Casos: um surto custa mais quanto mais provável, mais perto do fim e mais vizinhos à beira de estourar.
        let pressure = (price(table.outbreaks) / weights.outbreak) * (1 + Double(table.outbreaks) / 5)
        for disease in Disease.allCases {
            if table.remedies[disease.rawValue] == .erased { continue }
            var total = 0
            for city in City.all {
                let count = table.cases(disease, in: city)
                guard count > 0 else { continue }
                total += count
                var risk = Double(count) * weights.cube
                let near = table.places.map { $0.distance(to: city) }.min()!
                risk += Double(near) * Double(count) * 0.06
                if city.disease == disease, !table.isProtected(city, from: disease) {
                    let chance = outlook.soon[city.rawValue], later = outlook.later[city.rawValue]
                    let chain = Double(1 + city.neighbors.count { table.cases(disease, in: $0) == 3 })
                    let danger = count == 3 ? chance + later * 0.6 : count == 2 ? later * 0.25 + chance * 0.3 : later * 0.05
                    risk += (danger + (outlook.bottom[city.rawValue])) * weights.outbreak * pressure * chain
                }
                sum += risk
            }
            if total > 15 { sum += pow(Double(total - 15), 2) * 0.6 }
        }
        // Curas: quem está mais perto de cada uma, e o caminho até um posto.
        let posts = table.posts, players = table.players
        let open = Disease.allCases.filter { table.remedies[$0.rawValue] == .none }
        var needs = Array(repeating: 0.0, count: open.count * players)
        for (row, disease) in open.enumerated() {
            for seat in 0..<players {
                let count = table.cards(disease, of: seat).count, missing = max(0, table.cardsNeeded(by: seat) - count)
                var need = Double(missing) * weights.card + Double(missing * missing) * 0.35
                let place = table.places[seat]
                if missing == 0 {
                    need += Double(posts.map { place.distance(to: $0) }.min() ?? 9) * weights.travel - 4
                } else if missing <= weights.near {
                    // Alguém tem o que falta e pode chegar perto?
                    var meeting = Double.infinity
                    for other in 0..<players where other != seat {
                        for card in table.cards(disease, of: other) {
                            let spot = card.city!
                            let steps = table.roles[other] == .teacher ? table.places[other].distance(to: place)
                                : table.places[other].distance(to: spot) + place.distance(to: spot)
                            meeting = min(meeting, Double(steps))
                        }
                    }
                    if meeting < 9 { need -= (9 - meeting) * weights.reach }
                }
                needs[row * players + seat] = need
            }
        }
        // Reparte as curas entre as pessoas do jeito mais barato: quem junta duas cores enche a mão.
        func share(_ row: Int, _ load: UInt32) -> Double {
            guard row < open.count else { return 0 }
            var best = Double.infinity
            for seat in 0..<players {
                let held = Double(load >> UInt32(seat * 4) & 15)
                best = min(best, needs[row * players + seat] + held * weights.crowd + share(row + 1, load + 1 << UInt32(seat * 4)))
            }
            return best
        }
        let urgency = 1 + weights.haste * (1 - min(1, Double(table.cardsLeft) / 45))
        sum += (Double(open.count) * weights.cure + share(0, 0)) * urgency
        // Ajudas guardadas valem algo, e postos também.
        sum -= Double(table.hands.joined().count { $0.aid != nil }) * weights.aid
        if table.isCalm { sum -= outlook.calmWorth(table, weights.outbreak * pressure) }
        sum -= Double(min(4, posts.count)) * 1.1
        for place in table.places { sum += Double(posts.map { place.distance(to: $0) }.min() ?? 9) * 0.12 }
        return sum
    }
}

/// O que se pode esperar do monte de contágio, contando as camadas que todos conhecem.
struct Outlook {
    /// Chance de cada cidade sair no fim desta vez.
    private(set) var soon = Array(repeating: 0.0, count: City.count)
    /// E até a vez voltar a quem joga.
    private(set) var later = Array(repeating: 0.0, count: City.count)
    /// Chance de ser a cidade de uma epidemia nesta vez.
    private(set) var bottom = Array(repeating: 0.0, count: City.count)

    init(_ table: MutiraoRules.State) {
        let layers = table.threatLayers
        func chances(_ draws: Int) -> [Double] {
            var result = Array(repeating: 0.0, count: City.count), left = draws
            for layer in layers where left > 0 {
                let share = min(1, Double(left) / Double(layer.count))
                for city in layer { result[city.rawValue] = share }
                left -= layer.count
            }
            return result
        }
        let quiet = chances(table.rate), long = chances(table.rate * table.players)
        // Uma epidemia nas próximas duas cartas traz de volta o descarte.
        let pile = table.topPile
        let epidemic = table.hasDrawn || !pile.hasEpidemic ? 0 : min(1, 2 / Double(max(1, pile.cards)))
        let back = Double(table.threatDiscard.count + 1)
        for city in City.all {
            let index = city.rawValue, isOut = table.threatDiscard.contains(city)
            soon[index] = table.isCalm ? 0 : (1 - epidemic) * quiet[index] + (isOut ? epidemic * min(1, Double(table.rate) / back) : 0)
            later[index] = (1 - epidemic) * long[index] + (isOut ? epidemic * min(1, Double(table.rate * table.players) / back) : 0)
        }
        if let last = layers.last, epidemic > 0 {
            for city in last { bottom[city.rawValue] = epidemic / Double(last.count) }
        }
    }

    /// Cidades à beira de um surto.
    func urgent(_ table: MutiraoRules.State) -> Set<City> {
        Set(City.all.filter { table.cases($0.disease, in: $0) >= 2 })
    }

    /// Quanto vale pular este contágio.
    func calmWorth(_ table: MutiraoRules.State, _ outbreak: Double) -> Double {
        var worth = 0.0, left = table.rate
        for layer in table.threatLayers where left > 0 {
            let share = min(1, Double(left) / Double(layer.count))
            for city in layer where !table.isProtected(city, from: city.disease) {
                worth += share * (table.cases(city.disease, in: city) == 3 ? outbreak : 0.8)
            }
            left -= layer.count
        }
        return worth
    }
}
